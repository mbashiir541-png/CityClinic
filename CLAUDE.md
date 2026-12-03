# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

City Clinic clinic-management system, three parts sharing one MySQL database:

- `api/` — REST API, plain PHP 8 + PDO, no framework, no Composer.
- `web/` — staff web app (Admin / Receptionist / Doctor), vanilla JS ES modules, no build step. Talks only to the API.
- `app/` — Flutter patient app (`cityclinic_patient`). **`app/BLUEPRINT.md` is the spec** (decisions D1–D10, endpoints, screens, build phases). All 6 phases are done (see the Status section at the top of `app/BLUEPRINT.md` for what is verified and what is not). Booking (`screens/appointments/book_appointment_screen.dart`) is a 4-step state machine; on a 422 `start_time`/`appointment_date` error it returns to the time step and reloads slots. `AppointmentsProvider.changed()` after book/cancel makes Home and My appointments reload (`AsyncLoader.refreshOn`). Data screens use `AsyncLoader` (`core/widgets/async_loader.dart`) for loading/error/retry + pull-to-refresh. Widget tests share `test/helpers.dart` (`FakeServer`, `boot`, `tapButton`, `enter`, `scrollTo`); `test/small_screen_test.dart` fails on any overflow at 320×568 dp / 1.3× text. `integration_test/auth_flow_test.dart` (real app on an emulator vs real API) is written but has **not been run yet**.

`database/db.sql` is the schema + seed; `docs/plainuml.md` is the UML class diagram the schema was designed from.

## Commands

```bash
# Run API + web app (from repo root). Opens at http://localhost:8000 (index.html redirects to web/)
php -S localhost:8000
php -S 0.0.0.0:8000            # reachable from phones / Android emulator (use http://10.0.2.2:8000 there)

# Database: create/upgrade schema + seed data. Idempotent — safe to re-run on an existing DB
mysql -u root -p < database/db.sql

# PHP syntax check (there is no PHP test suite or linter config)
for f in api/api.php api/config.php api/src/*.php api/src/routes/*.php; do php -l "$f"; done

# API end-to-end tests: Postman collection (needs the server running and seeded DB)
npx newman run docs/postman/CityClinic.postman_collection.json --env-var "baseUrl=http://127.0.0.1:8099/api/api.php"
npx newman run docs/postman/CityClinic.postman_collection.json --env-var "baseUrl=http://127.0.0.1:8099/api/api.php" --folder "10. Patient app"   # one folder

# Flutter app
cd app && flutter run
cd app && flutter analyze
cd app && flutter test
cd app && flutter test test/api_client_test.dart --plain-name "status codes map to types"  # single test
cd app && flutter test test/live_api_test.dart --dart-define=LIVE_API=http://127.0.0.1:8099/api/api.php  # services vs real API (use a test DB: it writes data)
cd app && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/api.php --dart-define=CLINIC_PHONE=...
```

**Never run the Postman collection, `live_api_test.dart` or the integration test against the user's real database.** They write data (and leave test staff accounts behind, since users are never hard-deleted). Start a separate server on a test DB and an unused port, and always pass its URL explicitly (`--env-var "baseUrl=http://127.0.0.1:8099/api/api.php"`); `localhost` can resolve to IPv6 and reach a different server already listening on port 8000 (this happened once and wrote test users into the real DB).

The Postman collection must run as a whole or after `1. Auth → Login as Admin` (it stores the token and created ids in collection variables). It creates its own records and deletes them in folder 8, so it is repeatable.

## Configuration

`api/config.php` holds defaults; `api/config.local.php` (git-ignored) overrides them via `array_replace_recursive` and holds the real DB password — never put credentials in `config.php`. Env vars override both; the current names are `cityclinicHOST`, `cityclinicPORT`, `cityclinicNAME`, `cityclinicUSER`, `cityclinicPASS`. Local setup uses MySQL on port **3307**, database **`cityclinic`**. With `'debug' => true`, error responses include a `reason` field with the real PDO message — check it first when the UI shows "Database error".

## API architecture

- **Single entry point** `api/api.php`: sets CORS, `glob`-requires every `api/src/routes/*.php`, then matches `METHOD + path`. Path comes from `PATH_INFO` (`/api/api.php/patients/5`), `?route=`, or a mod_rewrite URL (`api/.htaccess`). Adding a new routes file needs no registration.
- Routes are declared with `route('GET', '/patients/{id}', fn($p) => ...)`; `{name}` placeholders only match digits and arrive as ints in `$p`. Handlers end with `json_response()` / `no_content()` (both `exit`).
- **Errors are exceptions**: throw `HttpError(status, message, ['errors' => [field => msg]])`. The router turns it into `{"error": ..., "errors": {...}}`. Uncaught `PDOException` 23000 becomes 409 (duplicate / FK in use); anything else 500. The web app maps `errors` keys onto form fields by `name`, so keep field keys equal to request field names.
- `api/src/bootstrap.php` provides everything shared: `db()` (lazy PDO, native prepares — **a named param cannot be used twice in one query**), `q($sql, $params)`, `body()`, `query_param()`, `validate($input, $rules, $partial)` (pipe rules: `required|string|email|int|bool|date|time|max:N|min:N|in:a,b`; `in:` normalises case; `time` appends `:00`; `$partial=true` for PUT skips missing fields), `set_clause()` for dynamic UPDATEs.
- **Auth**: opaque bearer tokens; only `sha256(token)` is stored in `api_tokens`. Expiry is computed by MySQL (`DATE_ADD(NOW(), …)`) so it compares consistently with `NOW()` — keep it that way. `auth()` returns the user with `roles[]` and `doctor_id`. Use `require_role(ROLE_ADMIN, ...)`, `has_role()`, `is_doctor_only()`. Doctor-only users are scoped to their own appointments: `find_appointment()` returns 404 for others' records, list endpoints force `doctor_id`.
- **Booking rules** live in `check_booking()` in `routes/appointments.php` and must run inside a transaction (it `SELECT … FOR UPDATE`s the doctor row): doctor active, slot inside a `doctor_schedules` block for that weekday, no overlap with non-cancelled appointments of the same doctor **or** patient, not in the past. Overlap test is `start < other_end AND end > other_start` (back-to-back allowed). `Cancelled` appointments free the slot; reactivating re-checks. `/doctors/{id}/availability` generates `slot_minutes` slots from the schedule using the same overlap logic.
- Domain invariants enforced in code (not by FKs): patients/doctors with appointments can't be deleted (409); users are never hard-deleted (DELETE disables + revokes tokens); at least one active Admin must remain; a user with a doctor profile must keep the Doctor role. Doctors are created via `POST /doctors`, which creates the `users` row + `user_roles` + `doctors` row in one transaction.
- Timezone is set from config (`Africa/Mogadishu`) and drives "today", weekday and past-time checks. `config()` loads `config.php` inside an isolated closure because that file's own variables (its `foreach $key`) would otherwise overwrite `config()`'s `$key` — keep it isolated.
- **Patient endpoints** are all in `routes/patient.php` under `/patient/...` and use `patient_auth()` (patient tokens), never `auth()`. The two token tables are separate, so a patient token gets 401 on staff routes and vice versa. Patient routes never accept a `patient_id`; they take it from the token and return 404 (not 403) for other patients' records. Patient booking reuses `check_booking()` and rewords its staff-facing messages; free slots come from the shared `doctor_slots()` in `doctors.php`. Login, claim and reset are throttled via `throttle_check/fail/clear()`; phones are compared via `normalize_phone()` on both sides.

## Database notes

- `db.sql` must stay idempotent: `CREATE TABLE IF NOT EXISTS`, `INSERT IGNORE`, and seed rows looked up by natural keys (email, role name, patient_code) with `WHERE NOT EXISTS` — never hard-coded ids, never DROP. Schema changes to existing tables therefore need a separate `ALTER` path; `CREATE TABLE IF NOT EXISTS` won't modify an existing table.
- Allowed values are enforced in PHP constants in `bootstrap.php` (`DAYS_OF_WEEK`, `GENDERS`, `APPOINTMENT_STATUSES`) and mirrored as CHECK constraints in `db.sql`; change both together.
- Seed logins: `admin@clinic.com / Admin@123`, `ali@clinic.com / Reception@123` (Receptionist), `ahmed@clinic.com / Doctor@123` (Doctor, works Sun & Mon 08:00–14:00).
- Patient app accounts live in separate tables (`patient_accounts`, `patient_tokens`, `patient_reset_codes`, `patient_auth_failures`). Test patient: phone `0611111111` / `Patient@123` (PAT001).

## Web app architecture

- `web/index.html` holds both the login screen and the app shell; `web/js/app.js` is a hash router (`#/patients/5`) mapping regexes to view functions in `web/js/views/`. Views have the signature `(viewEl, ...routeParams, isCurrent)`; check `isCurrent()` after every `await` before touching the DOM (guards against stale renders after navigation).
- `web/js/api.js`: the only place that calls `fetch`; base URL is `../api/api.php` relative to the page (override with `window.CLINIC_API_URL`). Token + user are kept in `localStorage`; any 401 triggers the global handler that returns to login. It sends both `Authorization: Bearer` and `X-Auth-Token` because XAMPP Apache can strip `Authorization`.
- `web/js/roles.js` holds role helpers; keep it separate from `app.js` to avoid an import cycle with the views. UI role checks are cosmetic — the API is the authority.
- `web/js/ui.js`: `html` tagged template **escapes interpolations**; wrap trusted markup in `raw()`. **Arrays are joined unescaped** (they're expected to be lists of `html`` ` fragments) — never interpolate an array of raw user strings, and don't `.join('')` a list before interpolating it (the joined string would be escaped). `modal({onSubmit})` closes on success and renders `ApiError.errors` inline on failure. `field()` builds form inputs.
- Responsive behaviour is CSS-only (`web/css/styles.css`): sidebar becomes a drawer at ≤860px; `table.responsive` becomes stacked cards at ≤680px using each `td`'s `data-label` — every new table cell needs a `data-label`, and multi-part cell content should be wrapped in a single `<div>`.

## Flutter app architecture (`app/lib`)

- Layering: `screens/` → `providers/` / `services/` → `core/network/api_client.dart`. **Only `ApiClient` does HTTP**; services are thin per-area wrappers returning models; screens never parse JSON.
- `ApiClient` maps every failure to `ApiException` (`core/errors`): network/timeout (15 s), 401, 403, 404, 409, 422 (with `fieldErrors` keyed by API field name), 429, server. 5xx and non-JSON never show raw server text. A 401 **only ends the session if a token was sent** (a wrong-password 401 on login must not log out).
- `AuthProvider` owns session state (`unknown` → splash, `unauthenticated`, `authenticated`), registers `ApiClient.onUnauthorized`, and is the router's `refreshListenable`. Startup network errors keep the stored token and show Retry instead of logging out. "Keep me signed in" off = token not written to `TokenStorage`.
- Routing guard is the pure function `authRedirect()` in `navigation/app_router.dart` (unit-tested); bottom-nav tabs are a `StatefulShellRoute` (`main_shell.dart`); `/book` sits outside the shell.
- Dates/times stay as the API's clinic-local strings (`YYYY-MM-DD`, `HH:MM:SS`) and are formatted with `core/utils/formatters.dart` without time-zone conversion. `Validators.phone`/`normalizePhone` mirror the API's `normalize_phone()`.
- `CityClinicApp` takes `ApiClient` + `TokenStorage` as constructor args so widget tests boot the whole app with `MockClient` + `MemoryTokenStorage` (see `test/widget_test.dart`). Note `flutter_test`'s widget binding blocks real HTTP; live API checks use a plain `test()` (`test/live_api_test.dart`).
- Config via `--dart-define`: `API_BASE_URL` (default 10.0.2.2 on Android, localhost elsewhere) and `CLINIC_PHONE` (empty = don't show a number). Debug/profile Android manifests allow cleartext HTTP; release does not.
