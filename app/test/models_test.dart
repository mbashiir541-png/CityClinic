import 'package:cityclinic_patient/models/appointment.dart';
import 'package:cityclinic_patient/models/doctor.dart';
import 'package:cityclinic_patient/models/patient.dart';
import 'package:flutter_test/flutter_test.dart';

/// JSON shapes copied from real responses of api/src/routes/patient.php.
void main() {
  test('AuthSession / Patient', () {
    final s = AuthSession.fromJson({
      'token': 'abc',
      'expires_at': '2026-12-26 18:00:00',
      'patient': {
        'id': 1,
        'patient_code': 'PAT001',
        'full_name': 'Mohamed Ali',
        'gender': 'Male',
        'dob': '1995-05-12',
        'phone': '0611111111',
        'address': 'Bosaso',
        'email': null,
        'login_phone': '0611111111',
      },
    });
    expect(s.token, 'abc');
    expect(s.patient.patientCode, 'PAT001');
    expect(s.patient.firstName, 'Mohamed');
    expect(s.patient.email, isNull);
    expect(s.patient.loginPhone, '0611111111');
  });

  test('Patient tolerates ids as strings and empty strings as null', () {
    final p = Patient.fromJson({'id': '7', 'patient_code': 'PAT007', 'full_name': 'A B', 'address': ''});
    expect(p.id, 7);
    expect(p.address, isNull);
  });

  test('Doctor list item and detail', () {
    final list = Doctor.fromJson({
      'id': 1,
      'name': 'Dr. Ahmed',
      'specialization': 'General Medicine',
      'working_days': ['Sunday', 'Monday'],
    });
    expect(list.workingDays, ['Sunday', 'Monday']);
    expect(list.schedules, isEmpty);

    final detail = Doctor.fromJson({
      'id': 1,
      'name': 'Dr. Ahmed',
      'specialization': null,
      'schedules': [
        {'day_of_week': 'Sunday', 'start_time': '08:00:00', 'end_time': '14:00:00'},
      ],
    });
    expect(detail.specialization, isNull);
    expect(detail.schedules.single.endTime, '14:00:00');
    expect(detail.workingDays, ['Sunday']); // derived from schedules
  });

  test('DayAvailability and AvailableDate', () {
    final a = DayAvailability.fromJson({
      'doctor_id': 1,
      'date': '2026-11-29',
      'day_of_week': 'Sunday',
      'working': true,
      'schedule': [],
      'slots': [
        {'start_time': '08:00:00', 'end_time': '08:30:00', 'available': true},
        {'start_time': '08:30:00', 'end_time': '09:00:00', 'available': false},
      ],
    });
    expect(a.slots, hasLength(2));
    expect(a.freeSlots.single.startTime, '08:00:00');

    final d = AvailableDate.fromJson({'date': '2026-11-29', 'day_of_week': 'Sunday', 'free_slots': 12});
    expect(d.freeSlots, 12);
  });

  test('Appointment', () {
    final a = Appointment.fromJson({
      'id': 10,
      'doctor_id': 1,
      'doctor_name': 'Dr. Ahmed',
      'specialization': 'General Medicine',
      'appointment_date': '2026-11-29',
      'start_time': '09:00:00',
      'end_time': '09:30:00',
      'status': 'No-Show',
      'can_cancel': false,
      'cancel_deadline': '2026-11-29 07:00:00',
    });
    expect(a.status, AppointmentStatus.noShow);
    expect(a.statusText, 'No-Show');
    expect(a.canCancel, isFalse);
    expect(parseStatus('Something new'), AppointmentStatus.unknown);
  });
}
