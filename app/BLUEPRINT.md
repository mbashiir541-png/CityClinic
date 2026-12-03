# City Clinic — Patient App Blueprint

The plan for turning `app/` (currently the `flutter create` starter) into the City Clinic patient app, and for adding the backend support patients need.

Read this together with the repo-root `CLAUDE.md`, which explains how the existing API, web app and database work.

---

## Status (all 6 phases implemented)

| Area | Verified by |
|---|---|
| Backend (section 4) | Postman folder "10. Patient app" plus the full staff collection on a test database (80 requests / 100 checks, repeatable); extra checks for claim, throttling (429), the cancel cutoff, cross-patient access (404) and reset-code expiry/reuse |
| Flutter services | `test/live_api_test.dart` against the real API on a test database |
| All 14 screens | Widget tests with a fake server (`flutter test`: 55 passing), including loading/empty/error/retry states and a 320×568 dp, 1.3× text overflow check on every screen |
| Real device / emulator | **Not yet run.** `integration_test/auth_flow_test.dart` is written; run it on an emulator against a test database |
| Web reset-code button (4.5) | Endpoint tested; the button itself not yet clicked in a browser |

How the review flaws were handled in the implementation:
1. Clinic phone: comes from `--dart-define=CLINIC_PHONE`; when empty, no number is shown (none is invented).
2. Records with no or outdated phone: the claim screen tells the patient to ask reception to update the phone, then retry.
3. Phone matching: the API compares `normalize_phone()` of both the stored and the typed number.
4. Simultaneous registrations: patient-code collisions retry with the next number.
5. Booking messages: patient endpoints reword `check_booking()`'s staff wording ("You already have…", "this time was just taken").
6. Device testing: see the table above.

Also fixed during implementation: `config()` ignored the clinic time zone (Europe/Berlin from `php.ini` was used instead); `config.php` is now loaded in an isolated scope.

---

## 1. Goal

A patient can, from their phone:

1. Create an account, or connect an account to the clinic record they already have.
2. Log in securely, stay logged in if they choose, and recover a forgotten password.
3. See a dashboard showing their next appointment.
4. Browse active doctors and see when they work.
5. Book an appointment in a free slot.
6. See upcoming appointments and past ones.
7. Cancel an appointment while cancellation is still allowed.
8. View and update the parts of their profile they are allowed to change.
9. Log out.

It must feel like a real healthcare app, not a demo.

### Ground rules

- **The API is the authority.** Flutter may show free slots and validate forms for convenience, but every permission and booking rule is enforced in PHP. Booking always goes through the existing `check_booking()`.
- **Additions only on the backend.** Staff endpoints, the web app and the existing tables keep working exactly as they do now. New behaviour goes in new tables, new routes and small, behaviour-preserving refactors.
- **Follow the existing API conventions:** `route()`, `validate()`, `HttpError`, `q()`, transactions, the `{error, errors}` response shape, and an idempotent `db.sql`.
- **Nothing fake.** No demo data, no simulated success, and no buttons that do nothing. If a feature needs backend support, build it.
- **Patients only ever reach their own data.** The patient ID always comes from the login token, never from the request.

---

## 2. What exists today

| Area | State |
|---|---|
| `patients` table | `id, patient_code, full_name, gender, dob, phone, address`. There is **no login data** (no email or password). |
| Staff login | `users` + `api_tokens`. `auth()` in `api/src/bootstrap.php` accepts staff tokens only. |
| Doctors | `GET /doctors`, `/doctors/{id}`, `/doctors/{id}/availability` exist but require a staff token, and they return doctor email and phone. |
| Booking rules | `check_booking()` in `api/src/routes/appointments.php`: doctor active, slot inside the schedule, no doctor or patient overlap, not in the past. It locks the doctor row, so it **must run inside a transaction**. |
| Appointment statuses | `Scheduled`, `Completed`, `Cancelled`, `No-Show` (`APPOINTMENT_STATUSES`). |
| Email / SMS | **None.** The server cannot send messages. |
| `app/` | The default counter app. |

**Missing for patients:** accounts, login and tokens, password recovery, "my profile", "my appointments", patient-safe doctor endpoints, and patient booking and cancellation.

---

## 3. Decisions

These answer the questions the original brief left open.

| # | Question | Decision |
|---|---|---|
| D1 | How does a patient log in? | **Phone number or email, plus a password.** At least one of the two is required. Either works at login. |
| D2 | What about people who already have a clinic record (registered at the desk, e.g. `PAT001`)? | **"I'm already a patient"** claims the existing record. The patient must match **patient code + date of birth + phone number** exactly, and the record must not already have an account. Otherwise **Register** creates a new patient record with an auto-generated code (`next_patient_code()`). |
| D3 | Forgot password, with no email or SMS available? | **A reset code issued at the clinic.** The patient asks at reception or by phone. A receptionist or admin opens the patient in the web app and clicks **"App password reset code"**, which shows a one-time 6-digit code valid for 30 minutes. The patient enters the code plus a new password in the app. The app's Forgot Password screen explains this; it never pretends to send an email. |
| D4 | When can a patient cancel? | Only `Scheduled` appointments, and only up to **2 hours** before the start (configurable). After that the app shows "please call the clinic". |
| D5 | Which profile fields can a patient edit? | **Phone, email and address.** Name, gender, date of birth and patient code are shown read-only; staff correct them. |
| D6 | Which doctor details can patients see? | Name, specialization and the weekly schedule. **Not** the doctor's email, phone or account status. |
| D7 | How are patient sessions kept? | Patients get their **own token table**, separate from staff tokens. A patient token therefore gets 401 on every staff endpoint, and a staff token gets 401 on every patient endpoint. Tokens last 30 days. If "Keep me signed in" is off, the app keeps the token in memory only. |
| D8 | Time zone | All dates and times are **clinic local time** (`Africa/Mogadishu`, from `api/config.php`). The app displays them as given and never converts them using the phone's time zone. |
| D9 | Appointment tabs | **Upcoming** (Scheduled, still in the future), **Past** (Completed, No-Show, and Scheduled appointments whose time has passed), **Cancelled**. "Past" replaces the brief's "Completed" tab so No-Show appointments have a home. |
| D10 | Notifications | Not supported by the backend, so the Settings screen has **no notification toggle**. Section 11 lists this as future work. |

---

## 4. Backend additions

### 4.1 Database (`database/db.sql`)

Add these after the existing tables, using `CREATE TABLE IF NOT EXISTS` so the script stays safe to re-run. **No changes to existing tables.**

```sql
-- One login account per patient record
CREATE TABLE IF NOT EXISTS patient_accounts (
    id INT AUTO_INCREMENT PRIMARY KEY,
    patient_id INT NOT NULL UNIQUE,
    email VARCHAR(100) NULL UNIQUE,
    phone VARCHAR(20) NULL UNIQUE,            -- normalised: digits only, leading + kept
    password VARCHAR(255) NOT NULL,           -- bcrypt (password_hash)
    status BOOLEAN DEFAULT TRUE,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (patient_id) REFERENCES patients(id),
    CHECK (email IS NOT NULL OR phone IS NOT NULL)
);

-- Patient login tokens (only sha256 of the token is stored, as with api_tokens)
CREATE TABLE IF NOT EXISTS patient_tokens (
    id INT AUTO_INCREMENT PRIMARY KEY,
    account_id INT NOT NULL,
    token_hash CHAR(64) NOT NULL UNIQUE,
    expires_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (account_id) REFERENCES patient_accounts(id) ON DELETE CASCADE
);

-- One-time reset codes issued by staff (D3)
CREATE TABLE IF NOT EXISTS patient_reset_codes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    account_id INT NOT NULL,
    code_hash CHAR(64) NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    expires_at DATETIME NOT NULL,
    used_at DATETIME NULL,
    created_by INT NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (account_id) REFERENCES patient_accounts(id) ON DELETE CASCADE,
    FOREIGN KEY (created_by) REFERENCES users(id)
);

-- Failed login / claim / reset attempts, for throttling guessing
CREATE TABLE IF NOT EXISTS patient_auth_failures (
    id INT AUTO_INCREMENT PRIMARY KEY,
    identifier VARCHAR(100) NOT NULL,
    ip VARCHAR(45) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_failures_lookup (identifier, created_at)
);
```

Add a seed patient account for testing: `PAT001` (Mohamed Ali), login phone `0611111111`, password `Patient@123`. Insert it only if missing, looked up by `patient_code`, following the existing seed style.

### 4.2 Config (`api/config.php`)

| Key | Default | Use |
|---|---|---|
| `patient_token_ttl_days` | `30` | Patient session length |
| `patient_cancel_cutoff_hours` | `2` | D4 |
| `reset_code_ttl_minutes` | `30` | D3 |
| `auth_max_failures` | `5` | Failed attempts allowed per identifier and IP… |
| `auth_failure_window_minutes` | `15` | …within this window, then 429 |

### 4.3 Shared helpers

- **`patient_auth()`** (in `bootstrap.php`, next to `auth()`): reads the bearer token, looks it up in `patient_tokens` (not expired) joined to an active `patient_accounts` row, and returns `['account_id', 'patient_id', 'email', 'phone']`. It throws `HttpError(401)` otherwise. Token expiry is computed in MySQL (`DATE_ADD(NOW(), …)`), the same way as staff tokens.
- **`normalize_phone()`:** strips spaces, dashes and brackets, and keeps a leading `+`. Used everywhere a login phone is stored or compared.
- **`doctor_slots(int $doctorId, string $date, int $excludeId = 0): array`:** the slot-building code moved **unchanged** out of the `GET /doctors/{id}/availability` closure in `doctors.php`. The staff route then calls it, so its response must stay byte-identical. The patient routes reuse it.
- **Throttling:** before checking credentials, count `patient_auth_failures` for the identifier and IP within the window. At the limit, throw `HttpError(429, 'Too many attempts. Try again in 15 minutes.')`. Record a row on each failure and clear the rows on success.

### 4.4 New endpoints: `api/src/routes/patient.php`

Everything below is under `/patient/…` and, except register, claim, login and reset, requires `patient_auth()`. **No endpoint accepts a `patient_id`.** It always comes from the token.

| Method | Path | Body / query | Result |
|---|---|---|---|
| POST | `/patient/auth/register` | `full_name`*, `password`* (8–72), `phone` and/or `email`, `gender`, `dob`, `address` | 201 `{token, expires_at, patient}`. Creates the `patients` row (auto code) and the account in one transaction. 422 if the phone or email is already registered. |
| POST | `/patient/auth/claim` | `patient_code`*, `dob`*, `phone`*, `password`*, `email` | 201 `{token, expires_at, patient}`. On a mismatch, a **generic** 422 "These details don't match our records". 409 if the record already has an account. Throttled. |
| POST | `/patient/auth/login` | `login`* (phone or email), `password`* | 200 `{token, expires_at, patient}`. 401 for wrong credentials, 403 for a disabled account. Throttled. |
| POST | `/patient/auth/logout` | — | 204. Deletes this token. |
| POST | `/patient/auth/reset` | `login`*, `code`*, `new_password`* | 200. Valid only if the code is unused, unexpired and has fewer than 5 attempts. Each wrong code increments `attempts`. On success, marks the code used and **deletes all of that account's tokens**. Throttled. |
| PUT | `/patient/auth/password` | `current_password`*, `new_password`* | 200. Other sessions are logged out. |
| GET | `/patient/me` | — | Profile: `patient_code, full_name, gender, dob, phone, address, email`. |
| PUT | `/patient/me` | `phone`, `email`, `address` (partial) | Updated profile. Any other field is **ignored**. The phone or email must stay unique among accounts, and at least one must remain. A phone change updates both `patients.phone` and `patient_accounts.phone`. |
| GET | `/patient/doctors` | `q` (name or specialization) | Active doctors only: `id, name, specialization, working_days[]`. |
| GET | `/patient/doctors/{id}` | — | `id, name, specialization, schedules[]`. 404 if inactive. |
| GET | `/patient/doctors/{id}/availability` | `date`* | `doctor_slots()` output: `day_of_week, working, schedule[], slots[{start_time, end_time, available}]`. |
| GET | `/patient/doctors/{id}/available-dates` | `from` (default today), `days` (default 14, max 60) | `[{date, day_of_week, free_slots}]` for days with at least 1 free slot. Powers step 2 of booking. |
| GET | `/patient/appointments` | `scope` = `upcoming` \| `past` \| `cancelled` (D9) | The patient's own appointments, with `doctor_name, specialization`. Upcoming sorted soonest first, the others newest first. |
| GET | `/patient/appointments/{id}` | — | The appointment, plus `can_cancel` (bool) and `cancel_deadline`. **404 if it belongs to another patient**: never 403, so other appointment IDs can't be detected. |
| POST | `/patient/appointments` | `doctor_id`*, `appointment_date`*, `start_time`* | 201 appointment. `end_time` = start + `slot_minutes`, computed on the server. Runs `check_booking()` inside a transaction, with `patient_id` taken from the token. 422 with `errors.start_time` when the slot is taken or invalid. |
| PATCH | `/patient/appointments/{id}/cancel` | — | 200 appointment with status `Cancelled`. 404 if not theirs. 422 if not `Scheduled` or past the cutoff (D4). |

### 4.5 Staff side (the only web app change)

- `POST /patients/{id}/app-reset-code` (Admin, Receptionist) returns `{code, expires_at}`. It creates a `patient_reset_codes` row and invalidates any earlier unused codes for that account. 404 if the patient has no app account.
- `GET /patients/{id}` gains one **additive** field, `app_account: {email, phone, status} | null`. Existing fields are unchanged.
- On the web app's patient detail page: an **"App account"** line in Details, and an **"App password reset code"** button (shown only when an account exists) that displays the code once in a modal.

---

## 5. Flutter app

### 5.1 Packages (latest stable at implementation time)

| Package | Why |
|---|---|
| `http` | HTTP client; `http/testing.dart` `MockClient` for tests |
| `provider` | App state (`ChangeNotifier`) |
| `go_router` | Navigation, auth redirect guard, bottom-nav shell |
| `flutter_secure_storage` | Token storage (Android Keystore / iOS Keychain) |
| `intl` | Date and time formatting |

Nothing else unless a real need appears.

### 5.2 Structure

```
app/lib/
├── main.dart                     # bootstrap only: config, providers, MaterialApp.router
├── core/
│   ├── config/app_config.dart    # API_BASE_URL from --dart-define
│   ├── theme/                    # colours, text styles, ThemeData (single source)
│   ├── network/api_client.dart   # the ONLY place that calls http
│   ├── errors/api_exception.dart # typed errors (see 5.4)
│   ├── utils/                    # date/time formatting, phone normalisation, validators
│   └── widgets/                  # shared: buttons, fields, loading/empty/error states, status badge
├── models/                       # Patient, Doctor, Schedule, Slot, AvailableDate, Appointment
├── services/                     # auth, profile, doctor, appointment (thin wrappers over ApiClient)
├── providers/                    # AuthProvider (session state), AppointmentsProvider
├── navigation/app_router.dart    # routes, redirect guard, bottom-nav ShellRoute
└── screens/
    ├── splash/  authentication/  home/  doctors/  appointments/  profile/  settings/
```

Screens never call `http` or parse JSON. Services never touch widgets.

### 5.3 Configuration

- The base URL comes from `--dart-define=API_BASE_URL=…`. The default is `http://10.0.2.2:8000/api/api.php` (Android emulator to the PC's `php -S 0.0.0.0:8000`). For a real phone, use the PC's LAN IP.
- **Android blocks plain `http` by default.** Add `android:usesCleartextTraffic="true"` to `android/app/src/debug/AndroidManifest.xml` and `profile/` **only**. Release builds must use HTTPS.
- Add the `INTERNET` permission to the **main** `AndroidManifest.xml`. Debug builds have it automatically; release builds do not.
- No secrets live in the app. It only knows the API URL.

### 5.4 API client and errors

`ApiClient` adds `Authorization: Bearer <token>` (and `X-Auth-Token`, as the web app does), JSON-encodes and decodes, applies a **15-second timeout**, and maps every failure to an `ApiException`:

| Case | Type | What the app does |
|---|---|---|
| No connection / timeout | `network` | "Can't reach the clinic server. Check your connection." + **Retry** |
| 401 | `unauthorized` | Clear the session, go to Login with "Your session has ended. Please log in again." |
| 404 | `notFound` | Screen-specific "not found" state |
| 409 | `conflict` | Show the server message |
| 422 | `validation` | Show `errors[field]` under the matching form field, otherwise `error` as a banner |
| 429 | `tooManyAttempts` | Show the server message (wait time) |
| 5xx / bad JSON | `server` | "Something went wrong on our side. Please try again." + **Retry** (never raw PHP/SQL text) |

A single listener on `unauthorized` in `AuthProvider` handles 401s for the whole app.

### 5.5 Session

- `AuthProvider` states: `unknown` (splash), `unauthenticated`, `authenticated(patient)`.
- On start, the splash screen reads the stored token and calls `GET /patient/me`. 200 means Home. 401, or no token, means Welcome. A network error shows an error state with Retry; it does not log the patient out.
- "Keep me signed in" on: the token goes to `flutter_secure_storage`. Off: memory only.
- The `go_router` redirect sends unauthenticated users to the auth screens and authenticated users away from them.

### 5.6 Screens

| # | Screen | Contents and behaviour | API |
|---|---|---|---|
| 1 | Splash | Logo, small progress indicator, session check (5.5) | `GET /patient/me` |
| 2 | Welcome | Name, one-line intro, **Log in**, **Create account**, "Already a patient at City Clinic? Connect your record" | — |
| 3 | Register | Full name, phone, email (optional if a phone is given), gender, date of birth, address (optional), password + confirm. Inline validation; server errors mapped to fields. | `POST /patient/auth/register` |
| 3b | Connect existing record | Patient code, date of birth, phone, new password + confirm, optional email. Explains where to find the patient code (appointment card, or ask reception). | `POST /patient/auth/claim` |
| 4 | Login | Phone-or-email, password with a show/hide toggle, **Keep me signed in**, Forgot password link | `POST /patient/auth/login` |
| 5 | Forgot password | Step 1 explains D3 and shows the clinic phone (from app config). Step 2: login + 6-digit code + new password + confirm. On success, go back to Login with a success message. | `POST /patient/auth/reset` |
| 6 | Home | "Good morning, {first name}", next upcoming appointment card (doctor, date, time, status) or an empty state, a **Book appointment** button, quick links to Doctors, Appointments and Profile. Pull to refresh. | `/patient/me`, `/patient/appointments?scope=upcoming` |
| 7 | Doctors | Search field, list of cards (name, specialization, working days, **View**) | `GET /patient/doctors?q=` |
| 8 | Doctor details | Name, specialization, weekly schedule (each day with its hours or "Off"), **Book with this doctor** | `GET /patient/doctors/{id}` |
| 9 | Book appointment | Stepper: doctor (preselected if coming from 8) → date (only dates from `available-dates`) → time (chips from `availability`; taken ones disabled) → review → confirm. **On a 422 conflict, show the server message, reload the slots for that date and return to the time step.** On success, show the confirmation, then open the appointment. | `available-dates`, `availability`, `POST /patient/appointments` |
| 10 | My appointments | Tabs: Upcoming / Past / Cancelled (D9). Cards with doctor, date, time and status badge. An empty state per tab. Pull to refresh. | `GET /patient/appointments?scope=` |
| 11 | Appointment details | All fields; **Cancel appointment** only when `can_cancel`, otherwise the reason (e.g. "Less than 2 hours to go — please call the clinic"). Confirm dialog before cancelling, then reload. | `GET /patient/appointments/{id}`, `PATCH …/cancel` |
| 12 | Profile | Read-only: patient code, name, gender, date of birth. Editable: phone, email, address with **Save**. Link to Settings. | `GET/PUT /patient/me` |
| 13 | Settings | Account info (login phone and email), **Appearance (Light / Dark)**, **Change password**, Privacy (what the clinic stores and who can see it), app version, **Log out** | `PUT /patient/auth/password` |
| 14 | Log out | Confirm dialog, then `POST /patient/auth/logout` (local logout still happens if this fails), clear storage, go to Welcome | `POST /patient/auth/logout` |

The bottom navigation has **Home, Doctors, Appointments, Profile**. Booking, details and settings screens push on top of the shell.

### 5.7 Design system

- **Colours:** the same teal as the web app (`#0F766E` primary), neutral greys, and status colours used only for status (Scheduled blue, Completed green, Cancelled red, No-Show amber). Light and dark themes are selectable in Settings; the selected appearance is saved on the device.
- **Shapes and spacing:** a single radius (16) for cards, buttons and inputs, and an 8-pt spacing scale.
- **Typography:** the system font (no bundled fonts), Material 3 text styles, and the user's text scaling respected.
- **States:** every API-backed screen uses the shared `LoadingView`, `EmptyView` and `ErrorView(onRetry)`. There are no infinite spinners; the 15-second timeout ends up in `ErrorView`.
- **Feedback:** a SnackBar for successes. Buttons show a spinner and are disabled while a request is in flight, so nothing is submitted twice.
- **Accessibility:** touch targets of at least 48 dp, semantic labels on icon buttons, colour never the only indicator (status badges also have text).
- **Sizes:** works from 320 dp wide phones to tablets. On wide screens the content is centred with a maximum width of about 600 dp.
- **Motion:** only the default page transitions and a short fade on the splash screen.

---

## 6. Security checklist

- [ ] Passwords stored with `password_hash` only. Tokens stored as sha256 only. Reset codes stored as sha256 only.
- [ ] Every `/patient/*` query is filtered by the `patient_id` from `patient_auth()`. Requests for other records return 404.
- [ ] Patient tokens are rejected by staff endpoints, and staff tokens by patient endpoints (separate token tables).
- [ ] `PUT /patient/me` ignores every field except phone, email and address.
- [ ] Patient doctor endpoints never return the doctor's email, phone or user data.
- [ ] Login, claim and reset are throttled (429). Claim and login errors don't reveal which detail was wrong.
- [ ] Password reset and password change revoke the account's other tokens.
- [ ] Booking only through `check_booking()` inside a transaction. Cancellation rules (D4) checked on the server.
- [ ] Flutter: the token is in secure storage (or memory only), any 401 ends the session, no credentials or test accounts are in the release code, and release builds are HTTPS-only.

---

## 7. Build order and "done when"

Do each phase fully before starting the next.

**Phase 1 — Backend**
Tables, config, helpers, `patient.php`, the reset-code endpoint and the web button.
*Done when:* a new Postman folder **"10. Patient app"** covers every endpoint in 4.4 and 4.5, including the failure cases (wrong password, throttling 429, claim mismatch, reset code expired or used, booking conflict, cancelling past the cutoff, another patient's appointment → 404, patient token on a staff endpoint → 401). It passes twice in a row, and **the whole existing collection still passes unchanged**.

**Phase 2 — Flutter foundation**
Dependencies, theme, config, `ApiClient` + `ApiException`, models, services, `AuthProvider`, router with guard, Android manifest changes.
*Done when:* `flutter analyze` is clean, and unit tests cover the model parsing and the `ApiClient` error mapping (using `MockClient`).

**Phase 3 — Authentication screens** (1–5, 3b, 14)
*Done when:* register, claim, login (phone and email), keep me signed in (restart the app), wrong password, forgot password with a real code from the web app, and logout all work against the local API.

**Phase 4 — Main screens** (6, 7, 8, 12, 13)
*Done when:* every screen shows real API data and its loading, empty and error states (tested with the server stopped).

**Phase 5 — Appointments** (9, 10, 11)
*Done when:* booking works end to end; a slot taken between choosing and confirming shows the conflict and offers new slots; cancellation respects D4; the tabs sort correctly.

**Phase 6 — Finish**
*Done when:* everything in section 8 passes, the security checklist is ticked, and the README and `CLAUDE.md` explain how to run the app.

---

## 8. Testing

- `flutter pub get`, `flutter analyze` (no errors or warnings), `flutter test`.
- **Unit tests:** model `fromJson`, `ApiClient` error mapping, validators, date formatting.
- **Widget tests:** login and register validation, the appointment tabs, the cancel button only when `can_cancel`, and the ErrorView retry.
- **Against the real API and MySQL:** an Android emulator (`--dart-define=API_BASE_URL=http://10.0.2.2:8000/api/api.php`, server on `php -S 0.0.0.0:8000`). Check the flows in Phases 3–5, plus:
  - an expired session (delete the token in the DB, then pull to refresh → back to Login)
  - the server stopped → network error with Retry
  - small (360×640) and large phone sizes, and large text scaling
- **Regression:** the existing Postman collection and the web app (log in as admin, receptionist and doctor, book, cancel) still work.

---

## 9. Run commands

```bash
# Backend (repo root), reachable from the emulator / phone
php -S 0.0.0.0:8000

# App
cd app
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/api.php      # Android emulator
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/api.php   # real phone on same Wi-Fi
flutter analyze
flutter test
```

Test patient (after `db.sql` is re-run): phone `0611111111` / `Patient@123`.

---

## 10. Implementation rules

1. Inspect the existing code before adding to it, and reuse existing helpers (`validate`, `q`, `HttpError`, `check_booking`, `next_patient_code`).
2. Do not invent columns or endpoints beyond this document. If something new turns out to be needed, add it here first.
3. Do not change existing staff endpoints' responses, except the single additive `app_account` field in 4.5.
4. Keep `db.sql` idempotent: no `DROP`, no hard-coded IDs.
5. No demo data in the app, no simulated success, no dead buttons, no swallowed errors.
6. Keep this blueprint up to date when a decision changes.

---

## 11. Out of scope (future work)

- Push or SMS notifications and reminders (needs a messaging service).
- Self-service password reset by email or SMS (needs a messaging service; it would replace D3's clinic-issued code).
- Staff screens to disable or manage patient app accounts (beyond the reset code).
- Doctor photos, bios or ratings (no such data exists).
- Rescheduling from the app (patients cancel and book again).
- Languages other than English.
