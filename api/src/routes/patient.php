<?php
/**
 * Patient app endpoints (see app/BLUEPRINT.md section 4.4).
 *
 * Every route here uses patient_auth() (patient tokens), never auth() (staff
 * tokens). No route accepts a patient_id: it always comes from the token.
 *
 * POST  /patient/auth/register | claim | login | logout | reset
 * PUT   /patient/auth/password
 * GET   /patient/me            PUT /patient/me
 * GET   /patient/doctors       /patient/doctors/{id}
 * GET   /patient/doctors/{id}/availability?date=   /patient/doctors/{id}/available-dates
 * GET   /patient/appointments?scope=upcoming|past|cancelled
 * GET   /patient/appointments/{id}
 * POST  /patient/appointments
 * PATCH /patient/appointments/{id}/cancel
 */

const PATIENT_LOGIN_FAILED = 'Wrong phone/email or password.';
const PATIENT_RESET_FAILED = 'This code is invalid or has expired. Please ask the clinic for a new code.';

function invalid(array $errors, string $message = 'Some fields are invalid.'): HttpError
{
    return new HttpError(422, $message, ['errors' => $errors]);
}

/** The patient's own profile, as returned by /patient/me and the auth endpoints. */
function patient_profile(int $patientId): array
{
    $row = q('SELECT p.id, p.patient_code, p.full_name, p.gender, p.dob, p.phone, p.address,
                     a.email, a.phone AS login_phone
              FROM patients p JOIN patient_accounts a ON a.patient_id = p.id
              WHERE p.id = ?', [$patientId])->fetch();
    $row['id'] = (int)$row['id'];
    return $row;
}

/** 422 if this phone/email is already used by another account. */
function assert_login_free(?string $phone, ?string $email, int $exceptAccountId = 0): void
{
    $errors = [];
    if ($phone && q('SELECT 1 FROM patient_accounts WHERE phone = ? AND id <> ?', [$phone, $exceptAccountId])->fetchColumn()) {
        $errors['phone'] = 'This phone number is already registered. Try logging in instead.';
    }
    if ($email && q('SELECT 1 FROM patient_accounts WHERE email = ? AND id <> ?', [$email, $exceptAccountId])->fetchColumn()) {
        $errors['email'] = 'This email is already registered. Try logging in instead.';
    }
    if ($errors) throw invalid($errors);
}

/** Find an account by phone or email (whatever the patient typed). */
function find_account_by_login(string $login): array|false
{
    if (str_contains($login, '@')) {
        return q('SELECT * FROM patient_accounts WHERE email = ?', [strtolower(trim($login))])->fetch();
    }
    return q('SELECT * FROM patient_accounts WHERE phone = ?', [normalize_phone($login)])->fetch();
}

function login_identifier(string $login): string
{
    return str_contains($login, '@') ? strtolower(trim($login)) : (string)normalize_phone($login);
}

function auth_response(int $accountId, int $patientId, int $status = 200): void
{
    [$token, $expires] = issue_patient_token($accountId);
    json_response(['token' => $token, 'expires_at' => $expires, 'patient' => patient_profile($patientId)], $status);
}

// =================================================================
// Auth
// =================================================================

route('POST', '/patient/auth/register', function () {
    $in = validate(body(), [
        'full_name' => 'required|string|max:100',
        'password'  => 'required|string|min:8|max:72',
        'phone'     => 'string|max:20',
        'email'     => 'email|max:100',
        'gender'    => 'in:' . implode(',', GENDERS),
        'dob'       => 'date',
        'address'   => 'string|max:255',
    ]);
    $in['phone'] = normalize_phone($in['phone']);
    if (!$in['phone'] && !$in['email']) {
        throw invalid(['phone' => 'Enter a phone number or an email address.']);
    }
    validate_dob($in['dob']);
    assert_login_free($in['phone'], $in['email']);

    db()->beginTransaction();
    // Two registrations at the same moment can pick the same next code; retry with
    // the following number (re-reading MAX would return the same snapshot value).
    $base = (int)substr(next_patient_code(), 3);
    for ($try = 0; ; $try++) {
        try {
            q('INSERT INTO patients (patient_code, full_name, gender, dob, phone, address) VALUES (?, ?, ?, ?, ?, ?)',
                [sprintf('PAT%03d', $base + $try), $in['full_name'], $in['gender'], $in['dob'], $in['phone'], $in['address']]);
            break;
        } catch (PDOException $e) {
            if ($try >= 3 || $e->getCode() !== '23000') throw $e;
        }
    }
    $patientId = (int)db()->lastInsertId();
    q('INSERT INTO patient_accounts (patient_id, email, phone, password) VALUES (?, ?, ?, ?)',
        [$patientId, $in['email'], $in['phone'], password_hash($in['password'], PASSWORD_BCRYPT)]);
    $accountId = (int)db()->lastInsertId();
    db()->commit();

    auth_response($accountId, $patientId, 201);
});

route('POST', '/patient/auth/claim', function () {
    $in = validate(body(), [
        'patient_code' => 'required|string|max:30',
        'dob'          => 'required|date',
        'phone'        => 'required|string|max:20',
        'password'     => 'required|string|min:8|max:72',
        'email'        => 'email|max:100',
    ]);
    $identifier = 'claim:' . strtolower($in['patient_code']);
    throttle_check($identifier);

    $phone = normalize_phone($in['phone']);
    $patient = q('SELECT id, phone FROM patients WHERE patient_code = ? AND dob = ?', [$in['patient_code'], $in['dob']])->fetch();
    // Compare phones after normalising BOTH sides (staff may have typed spaces/dashes)
    if (!$patient || !$phone || normalize_phone($patient['phone']) !== $phone) {
        throttle_fail($identifier);
        throw new HttpError(422, "These details don't match our records. Check them, or ask the clinic to update your phone number.");
    }
    if (q('SELECT 1 FROM patient_accounts WHERE patient_id = ?', [$patient['id']])->fetchColumn()) {
        throw new HttpError(409, 'This record already has an app account. Log in, or ask the clinic for a password reset code.');
    }
    assert_login_free($phone, $in['email']);

    q('INSERT INTO patient_accounts (patient_id, email, phone, password) VALUES (?, ?, ?, ?)',
        [$patient['id'], $in['email'], $phone, password_hash($in['password'], PASSWORD_BCRYPT)]);
    $accountId = (int)db()->lastInsertId();
    throttle_clear($identifier);

    auth_response($accountId, (int)$patient['id'], 201);
});

route('POST', '/patient/auth/login', function () {
    $in = validate(body(), ['login' => 'required|string|max:100', 'password' => 'required|string']);
    $identifier = login_identifier($in['login']);
    throttle_check($identifier);

    $account = find_account_by_login($in['login']);
    if (!$account || !password_verify($in['password'], $account['password'])) {
        throttle_fail($identifier);
        throw new HttpError(401, PATIENT_LOGIN_FAILED);
    }
    if (!$account['status']) {
        throw new HttpError(403, 'This account is disabled. Please contact the clinic.');
    }
    throttle_clear($identifier);
    auth_response((int)$account['id'], (int)$account['patient_id']);
});

route('POST', '/patient/auth/logout', function () {
    patient_auth();
    q('DELETE FROM patient_tokens WHERE token_hash = ?', [hash('sha256', bearer_token())]);
    no_content();
});

route('POST', '/patient/auth/reset', function () {
    $in = validate(body(), [
        'login'        => 'required|string|max:100',
        'code'         => 'required|string|max:10',
        'new_password' => 'required|string|min:8|max:72',
    ]);
    $identifier = 'reset:' . login_identifier($in['login']);
    throttle_check($identifier);

    $account = find_account_by_login($in['login']);
    $code = $account ? q('SELECT * FROM patient_reset_codes
                          WHERE account_id = ? AND used_at IS NULL AND expires_at > NOW() AND attempts < 5
                          ORDER BY id DESC LIMIT 1', [$account['id']])->fetch() : false;
    if (!$code || !hash_equals($code['code_hash'], hash('sha256', $in['code']))) {
        if ($code) q('UPDATE patient_reset_codes SET attempts = attempts + 1 WHERE id = ?', [$code['id']]);
        throttle_fail($identifier);
        throw invalid(['code' => PATIENT_RESET_FAILED], PATIENT_RESET_FAILED);
    }

    db()->beginTransaction();
    q('UPDATE patient_accounts SET password = ? WHERE id = ?', [password_hash($in['new_password'], PASSWORD_BCRYPT), $account['id']]);
    q('UPDATE patient_reset_codes SET used_at = NOW() WHERE id = ?', [$code['id']]);
    q('DELETE FROM patient_tokens WHERE account_id = ?', [$account['id']]); // log out everywhere
    db()->commit();
    throttle_clear($identifier);

    json_response(['message' => 'Your password has been changed. You can now log in.']);
});

route('PUT', '/patient/auth/password', function () {
    $me = patient_auth();
    $in = validate(body(), [
        'current_password' => 'required|string',
        'new_password'     => 'required|string|min:8|max:72',
    ]);
    $hash = q('SELECT password FROM patient_accounts WHERE id = ?', [$me['account_id']])->fetchColumn();
    if (!password_verify($in['current_password'], $hash)) {
        throw invalid(['current_password' => 'Your current password is wrong.']);
    }
    q('UPDATE patient_accounts SET password = ? WHERE id = ?', [password_hash($in['new_password'], PASSWORD_BCRYPT), $me['account_id']]);
    // Log out other devices, keep this one
    q('DELETE FROM patient_tokens WHERE account_id = ? AND token_hash <> ?', [$me['account_id'], hash('sha256', bearer_token())]);
    json_response(['message' => 'Password changed.']);
});

// =================================================================
// Profile
// =================================================================

route('GET', '/patient/me', function () {
    json_response(patient_profile(patient_auth()['patient_id']));
});

route('PUT', '/patient/me', function () {
    $me = patient_auth();
    // Only these fields are editable by patients; anything else in the body is ignored.
    $in = validate(body(), [
        'phone'   => 'string|max:20',
        'email'   => 'email|max:100',
        'address' => 'string|max:255',
    ], true);
    if (array_key_exists('phone', $in)) $in['phone'] = normalize_phone($in['phone']);

    $phone = array_key_exists('phone', $in) ? $in['phone'] : $me['phone'];
    $email = array_key_exists('email', $in) ? $in['email'] : $me['email'];
    if (!$phone && !$email) {
        throw invalid(['phone' => 'Keep at least a phone number or an email address to log in with.']);
    }
    assert_login_free(array_key_exists('phone', $in) ? $phone : null, array_key_exists('email', $in) ? $email : null, $me['account_id']);

    db()->beginTransaction();
    if (array_key_exists('phone', $in) || array_key_exists('email', $in)) {
        q('UPDATE patient_accounts SET phone = ?, email = ? WHERE id = ?', [$phone, $email, $me['account_id']]);
    }
    $patientFields = array_intersect_key($in, array_flip(['phone', 'address']));
    if ($patientFields) {
        q('UPDATE patients SET ' . set_clause($patientFields) . ' WHERE id = :id', $patientFields + ['id' => $me['patient_id']]);
    }
    db()->commit();

    json_response(patient_profile($me['patient_id']));
});

// =================================================================
// Doctors (patient-safe: no email, phone or account data)
// =================================================================

/** Active doctor or 404. */
function patient_doctor(int $id): array
{
    $d = q('SELECT d.id, u.name, d.specialization FROM doctors d JOIN users u ON u.id = d.user_id
            WHERE d.id = ? AND d.status = 1 AND u.status = 1', [$id])->fetch();
    if (!$d) throw new HttpError(404, 'Doctor not found.');
    $d['id'] = (int)$d['id'];
    return $d;
}

function schedule_view(array $rows): array
{
    return array_map(fn($s) => [
        'day_of_week' => $s['day_of_week'],
        'start_time'  => $s['start_time'],
        'end_time'    => $s['end_time'],
    ], $rows);
}

route('GET', '/patient/doctors', function () {
    patient_auth();
    $search = query_param('q', '');
    $where = '';
    $params = [];
    if ($search !== '') {
        $where = ' AND (u.name LIKE ? OR d.specialization LIKE ?)';
        $params = ["%$search%", "%$search%"];
    }
    $doctors = q("SELECT d.id, u.name, d.specialization FROM doctors d JOIN users u ON u.id = d.user_id
                  WHERE d.status = 1 AND u.status = 1 $where ORDER BY u.name", $params)->fetchAll();

    $days = [];
    if ($doctors) {
        $ids = array_column($doctors, 'id');
        $marks = implode(',', array_fill(0, count($ids), '?'));
        foreach (q("SELECT DISTINCT doctor_id, day_of_week FROM doctor_schedules WHERE doctor_id IN ($marks)
                    ORDER BY FIELD(day_of_week,'Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday')", $ids) as $r) {
            $days[$r['doctor_id']][] = $r['day_of_week'];
        }
    }
    json_response(['data' => array_map(fn($d) => [
        'id'             => (int)$d['id'],
        'name'           => $d['name'],
        'specialization' => $d['specialization'],
        'working_days'   => $days[$d['id']] ?? [],
    ], $doctors)]);
});

route('GET', '/patient/doctors/{id}', function ($p) {
    patient_auth();
    $doctor = patient_doctor($p['id']);
    $doctor['schedules'] = schedule_view(doctor_schedules($p['id']));
    json_response($doctor);
});

route('GET', '/patient/doctors/{id}/availability', function ($p) {
    patient_auth();
    patient_doctor($p['id']);
    $in = validate(['date' => query_param('date')], ['date' => 'required|date']);
    [$day, $blocks, $slots] = doctor_slots($p['id'], $in['date']);
    json_response([
        'doctor_id'   => $p['id'],
        'date'        => $in['date'],
        'day_of_week' => $day,
        'working'     => (bool)$blocks,
        'schedule'    => $blocks,
        'slots'       => $slots,
    ]);
});

route('GET', '/patient/doctors/{id}/available-dates', function ($p) {
    patient_auth();
    patient_doctor($p['id']);
    $in = validate(['from' => query_param('from'), 'days' => query_param('days')], ['from' => 'date', 'days' => 'int']);
    $today = date('Y-m-d');
    $from = ($in['from'] && $in['from'] > $today) ? $in['from'] : $today;
    $days = min(60, max(1, $in['days'] ?? 14));

    $workDays = q('SELECT DISTINCT day_of_week FROM doctor_schedules WHERE doctor_id = ?', [$p['id']])->fetchAll(PDO::FETCH_COLUMN);
    $result = [];
    for ($i = 0; $i < $days; $i++) {
        $date = date('Y-m-d', strtotime("$from +$i day"));
        if (!in_array(date('l', strtotime($date)), $workDays, true)) continue;
        [$day, , $slots] = doctor_slots($p['id'], $date);
        $free = count(array_filter($slots, fn($s) => $s['available']));
        if ($free > 0) $result[] = ['date' => $date, 'day_of_week' => $day, 'free_slots' => $free];
    }
    json_response(['data' => $result]);
});

// =================================================================
// Appointments (always scoped to the logged-in patient)
// =================================================================

const PATIENT_APPOINTMENT_SELECT = 'SELECT a.id, a.doctor_id, u.name AS doctor_name, d.specialization,
        a.appointment_date, a.start_time, a.end_time, a.status
    FROM appointments a JOIN doctors d ON d.id = a.doctor_id JOIN users u ON u.id = d.user_id';

/** Adds can_cancel / cancel_deadline (cutoff rule D4). */
function patient_appointment_view(array $a): array
{
    $start = strtotime("{$a['appointment_date']} {$a['start_time']}");
    $deadline = $start - (int)config('patient_cancel_cutoff_hours') * 3600;
    $a['id'] = (int)$a['id'];
    $a['doctor_id'] = (int)$a['doctor_id'];
    $a['can_cancel'] = $a['status'] === 'Scheduled' && time() < $deadline;
    $a['cancel_deadline'] = date('Y-m-d H:i:s', $deadline);
    return $a;
}

/** The patient's own appointment, or 404 (never 403, so other ids can't be probed). */
function patient_appointment(int $id, int $patientId): array
{
    $a = q(PATIENT_APPOINTMENT_SELECT . ' WHERE a.id = ? AND a.patient_id = ?', [$id, $patientId])->fetch();
    if (!$a) throw new HttpError(404, 'Appointment not found.');
    return patient_appointment_view($a);
}

route('GET', '/patient/appointments', function () {
    $me = patient_auth();
    $in = validate(['scope' => query_param('scope') ?: 'upcoming'], ['scope' => 'in:upcoming,past,cancelled']);
    // "Now" comes from PHP (clinic timezone), not MySQL, to match check_booking()
    $today = date('Y-m-d');
    $now = date('H:i:s');
    $future = '(a.appointment_date > ? OR (a.appointment_date = ? AND a.start_time > ?))';

    switch ($in['scope']) {
        case 'upcoming':
            $where = "a.status = 'Scheduled' AND $future";
            $params = [$today, $today, $now];
            $order = 'a.appointment_date ASC, a.start_time ASC';
            break;
        case 'past':
            $where = "(a.status IN ('Completed', 'No-Show') OR (a.status = 'Scheduled' AND NOT $future))";
            $params = [$today, $today, $now];
            $order = 'a.appointment_date DESC, a.start_time DESC';
            break;
        default:
            $where = "a.status = 'Cancelled'";
            $params = [];
            $order = 'a.appointment_date DESC, a.start_time DESC';
    }
    $rows = q(PATIENT_APPOINTMENT_SELECT . " WHERE a.patient_id = ? AND $where ORDER BY $order",
        array_merge([$me['patient_id']], $params))->fetchAll();
    json_response(['data' => array_map('patient_appointment_view', $rows)]);
});

route('GET', '/patient/appointments/{id}', function ($p) {
    json_response(patient_appointment($p['id'], patient_auth()['patient_id']));
});

route('POST', '/patient/appointments', function () {
    $me = patient_auth();
    $in = validate(body(), [
        'doctor_id'        => 'required|int',
        'appointment_date' => 'required|date',
        'start_time'       => 'required|time',
    ]);
    patient_doctor($in['doctor_id']);
    $booking = $in + [
        'patient_id' => $me['patient_id'],
        'end_time'   => date('H:i:s', strtotime("{$in['appointment_date']} {$in['start_time']}") + (int)config('slot_minutes') * 60),
    ];

    db()->beginTransaction();
    try {
        check_booking($booking); // the same rules staff bookings use
    } catch (HttpError $e) {
        db()->rollBack();
        // Reword staff-oriented messages for the patient
        $errors = $e->details['errors'] ?? [];
        foreach ($errors as $field => $msg) {
            if (str_starts_with($msg, 'The doctor already has an appointment')) {
                $errors[$field] = 'Sorry, this time was just taken. Please choose another time.';
            } elseif (str_starts_with($msg, 'The patient already has an appointment')) {
                $errors[$field] = str_replace('The patient already has', 'You already have', $msg);
            } elseif (str_starts_with($msg, 'End time must be after start time')) {
                $errors[$field] = 'This time is not available. Please choose another time.';
            }
        }
        throw new HttpError($e->getCode(), $e->getMessage(), ['errors' => $errors]);
    }
    q('INSERT INTO appointments (patient_id, doctor_id, appointment_date, start_time, end_time, status)
       VALUES (?, ?, ?, ?, ?, ?)',
        [$me['patient_id'], $booking['doctor_id'], $booking['appointment_date'], $booking['start_time'], $booking['end_time'], 'Scheduled']);
    $id = (int)db()->lastInsertId();
    db()->commit();

    json_response(patient_appointment($id, $me['patient_id']), 201);
});

route('PATCH', '/patient/appointments/{id}/cancel', function ($p) {
    $me = patient_auth();
    $a = patient_appointment($p['id'], $me['patient_id']);
    if ($a['status'] !== 'Scheduled') {
        throw new HttpError(422, 'Only scheduled appointments can be cancelled.');
    }
    if (!$a['can_cancel']) {
        throw new HttpError(422, sprintf('Appointments can only be cancelled up to %d hours before they start. Please call the clinic.',
            (int)config('patient_cancel_cutoff_hours')));
    }
    q("UPDATE appointments SET status = 'Cancelled' WHERE id = ? AND patient_id = ?", [$p['id'], $me['patient_id']]);
    json_response(patient_appointment($p['id'], $me['patient_id']));
});
