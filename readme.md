# City Clinic — Clinic Management System

A responsive web app plus a REST API (PHP + MySQL) for managing patients, doctors, doctor schedules, appointments and staff accounts.

```
CityClinic/
├── api/                    REST API (plain PHP 8 + PDO, no framework)
│   ├── api.php             entry point / router
│   ├── config.php          settings (put secrets in config.local.php)
│   ├── .htaccess           Authorization header fix + pretty URLs for Apache
│   └── src/
│       ├── bootstrap.php   DB, JSON, validation, auth helpers
│       └── routes/         auth, dashboard, patients, doctors, appointments, users
├── web/                    responsive front end (HTML/CSS/vanilla JS, no build step)
│   ├── index.html
│   ├── css/styles.css
│   └── js/                 api client, UI helpers, one file per page
├── database/
│   ├── db.sql              schema + sample data (safe to re-run)
│   └── queries.sql         handy test queries
├── docs/
│   ├── plainuml.md         UML class diagram (PlantUML)
│   └── diagram-prompt.md   original diagram brief
└── index.html              redirects to web/
```

## Setup

### 1. Database
Run the script in MySQL Workbench or from the command line:

```bash
mysql -u root -p < database/db.sql
```

It creates the `cityclinic` database. It is **safe to run on an existing database**: it never drops anything; it only creates missing tables (including `api_tokens` and the patient-app tables), replaces the old `REPLACE_WITH_HASH` placeholder passwords with real ones, and inserts sample rows that are missing.

### 2. Database password
Create `api/config.local.php` (it is git-ignored):

```php
<?php
return ['db' => [
    'user' => 'root',
    'pass' => 'YOUR_MYSQL_PASSWORD',
    'port' => 3307,          // the MySQL server that holds the cityclinic database
    'name' => 'cityclinic',
]];
```

Environment variables override both files: `cityclinicHOST`, `cityclinicPORT`, `cityclinicNAME`, `cityclinicUSER`, `cityclinicPASS`.

### 3. Run it
**Option A — PHP built-in server** (simplest):
```bash
cd CityClinic
php -S localhost:8000
```
Open http://localhost:8000

**Option B — XAMPP Apache:** copy (or symlink) the `CityClinic` folder into `C:\xampp\htdocs\`, start Apache and open http://localhost/CityClinic/

### 4. Sign in
| Role | Email | Password |
|---|---|---|
| Admin | admin@clinic.com | Admin@123 |
| Receptionist | ali@clinic.com | Reception@123 |
| Doctor | ahmed@clinic.com | Doctor@123 |

**Change these passwords** using "Change password" in the sidebar.

## Roles

| | Admin | Receptionist | Doctor |
|---|:-:|:-:|:-:|
| View dashboard, patients, doctors | ✓ | ✓ | ✓ |
| Add / edit patients | ✓ | ✓ | |
| Delete patients (only if no appointments) | ✓ | | |
| Book / reschedule / cancel appointments | ✓ | ✓ | |
| Mark appointment Completed / No-Show | ✓ | ✓ | own only |
| See appointments | all | all | own only |
| Manage doctors & schedules | ✓ | | |
| Manage staff accounts | ✓ | | |

## Booking rules (enforced by the API)
- The doctor must be active and **working at that time** (inside a schedule block for that weekday).
- **No double-booking**: an appointment cannot overlap another non-cancelled appointment of the same doctor **or** the same patient. Back-to-back is fine.
- No booking in the past; end time must be after start time.
- Cancelling frees the slot. Re-opening a cancelled appointment re-checks the rules.
- Bookings run inside a transaction that locks the doctor, so two receptionists cannot take the same slot at the same moment.

## REST API

Base URL: `/api/api.php` (with Apache mod_rewrite, `/api/...` also works).
Send `Authorization: Bearer <token>` (from `/auth/login`) on every request except login.
All bodies and responses are JSON. Errors look like `{"error": "...", "errors": {"field": "message"}}` with status 401/403/404/409/422.

| Method | Path | Notes |
|---|---|---|
| POST | `/auth/login` | `{email, password}` → `{token, expires_at, user}` |
| POST | `/auth/logout` | |
| GET | `/auth/me` | current user + roles |
| PUT | `/auth/password` | `{current_password, new_password}` |
| GET | `/dashboard?date=` | totals, status breakdown, the day's appointments |
| GET | `/patients?q=&page=&per_page=` | search by name / code / phone |
| POST | `/patients` | `patient_code` is generated if left out (PAT003…) |
| GET / PUT / DELETE | `/patients/{id}` | GET includes appointment history |
| GET | `/doctors?active=1` | |
| POST | `/doctors` | `{name, email, password, specialization, phone}`, creates login + profile |
| GET / PUT / DELETE | `/doctors/{id}` | GET includes weekly schedule |
| GET / POST | `/doctors/{id}/schedules` | `{day_of_week, start_time, end_time}` |
| PUT / DELETE | `/schedules/{id}` | |
| GET | `/doctors/{id}/availability?date=` | 30-min slots marked free/booked |
| GET | `/appointments?date=&from=&to=&doctor_id=&patient_id=&status=&q=` | |
| POST | `/appointments` | `{patient_id, doctor_id, appointment_date, start_time, end_time}` |
| GET / PUT / DELETE | `/appointments/{id}` | |
| PATCH | `/appointments/{id}/status` | `{status}`: Scheduled, Completed, Cancelled, No-Show |
| GET | `/roles` | |
| GET / POST | `/users` | `{name, email, password, roles: [...]}` |
| GET / PUT / DELETE | `/users/{id}` | DELETE disables the account |

### Postman
Import [docs/postman/CityClinic.postman_collection.json](docs/postman/CityClinic.postman_collection.json) into Postman (**Import → File**).
Run **1. Auth → Login as Admin** first; the token is saved automatically and used by every other request.
You can also run the whole collection with the Collection Runner. **It writes data** (test doctors, staff accounts, patients, appointments). The patient-app folder creates a new patient account and cancelled appointment each run; those records remain. Other folders delete most test records, but test staff/doctor *login accounts* stay (users are never hard-deleted). **Run it against a disposable test database, never the clinic's real one.** From the command line, point it at a test server explicitly:

```bash
npx newman run docs/postman/CityClinic.postman_collection.json --env-var "baseUrl=http://127.0.0.1:8099/api/api.php"
```

Example:
```bash
curl -X POST http://localhost:8000/api/api.php/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@clinic.com","password":"Admin@123"}'
```

## Patient app (Flutter, `app/`)

A mobile app for patients: register (or connect an existing clinic record), log in, browse doctors and their hours, book a free time, see upcoming/past/cancelled appointments, cancel up to 2 hours before, edit contact details, change password. The full specification is [app/BLUEPRINT.md](app/BLUEPRINT.md).

**Setup**
1. Re-run `database/db.sql` on your database (adds the patient tables and a test patient).
2. Start the API so the phone/emulator can reach it: `php -S 0.0.0.0:8000` in the repo root.
3. Run the app:
   ```bash
   cd app
   flutter pub get
   flutter run                                                                    # Android emulator (uses http://10.0.2.2:8000)
   flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/api.php     # real phone on the same Wi-Fi
   flutter run --dart-define=CLINIC_PHONE=+252...                                 # optional: shown on Forgot password
   ```
Test patient: phone `0611111111` / `Patient@123` (PAT001).

**Forgot password**: the clinic cannot send email/SMS, so a receptionist opens the patient in the web app and clicks **App password reset code**; the patient enters that 6-digit code (valid 30 minutes) in the app.

**Tests**: `flutter analyze`, `flutter test` (unit + widget tests with a fake server). Against a running API on a test database: `flutter test test/live_api_test.dart --dart-define=LIVE_API=http://127.0.0.1:8099/api/api.php`, and on an emulator `flutter test integration_test/auth_flow_test.dart -d emulator-5554`.

## Going to production
- Set `'debug' => false` and a real `'cors_origin'` in `config.local.php`.
- Use a MySQL user with access only to `cityclinic` instead of `root`.
- Build the patient app with an **HTTPS** `API_BASE_URL` (release builds refuse plain http).
- Serve over HTTPS.
