// Talks to a REAL City Clinic API, so it only runs when asked to:
//
//   flutter test test/live_api_test.dart --dart-define=LIVE_API=http://localhost:8000/api/api.php
//
// Use a test database: it registers a patient and books/cancels an appointment.
import 'dart:math';

import 'package:cityclinic_patient/core/errors/api_exception.dart';
import 'package:cityclinic_patient/core/network/api_client.dart';
import 'package:cityclinic_patient/models/appointment.dart';
import 'package:cityclinic_patient/services/appointment_service.dart';
import 'package:cityclinic_patient/services/auth_service.dart';
import 'package:cityclinic_patient/services/doctor_service.dart';
import 'package:cityclinic_patient/services/profile_service.dart';
import 'package:flutter_test/flutter_test.dart';

const liveApi = String.fromEnvironment('LIVE_API');

void main() {
  test('services work end to end against the real API', () async {
    final api = ApiClient(baseUrl: liveApi);
    final auth = AuthService(api);
    final profile = ProfileService(api);
    final doctors = DoctorService(api);
    final appointments = AppointmentService(api);
    var sessionEnded = false;
    api.onUnauthorized = () => sessionEnded = true;

    // Wrong password: typed error, and NOT treated as a session end
    final wrong = await auth.login('0611111111', 'wrong-password').then<ApiException?>((_) => null,
        onError: (Object e) => e as ApiException);
    expect(wrong?.type, ApiErrorType.unauthorized);
    expect(sessionEnded, isFalse);

    // Register
    final phone = '0698${100000 + Random().nextInt(899999)}';
    final session = await auth.register(fullName: 'Live Test', password: 'Patient@123', phone: '${phone.substring(0, 4)} ${phone.substring(4)}');
    expect(session.patient.loginPhone, phone); // server normalised the spaces
    api.token = session.token;

    // Profile
    final updated = await profile.update(address: 'Bosaso');
    expect(updated.address, 'Bosaso');
    expect((await profile.me()).patientCode, session.patient.patientCode);

    // Doctors → dates → slots
    final list = await doctors.list();
    final doc = list.firstWhere((d) => d.workingDays.isNotEmpty);
    final detail = await doctors.detail(doc.id);
    expect(detail.schedules, isNotEmpty);
    final dates = await doctors.availableDates(doc.id);
    expect(dates, isNotEmpty);
    final day = await doctors.availability(doc.id, dates.first.date);
    final slot = day.freeSlots.last;

    // Book, conflict, cancel
    final booked = await appointments.book(doctorId: doc.id, date: day.date, startTime: slot.startTime);
    expect(booked.status, AppointmentStatus.scheduled);
    expect(booked.canCancel, isTrue);

    final conflict = await appointments
        .book(doctorId: doc.id, date: day.date, startTime: slot.startTime)
        .then<ApiException?>((_) => null, onError: (Object e) => e as ApiException);
    expect(conflict?.type, ApiErrorType.validation);
    expect(conflict?.fieldError('start_time'), isNotNull);

    expect((await appointments.list(AppointmentScope.upcoming)).map((a) => a.id), contains(booked.id));
    final cancelled = await appointments.cancel(booked.id);
    expect(cancelled.status, AppointmentStatus.cancelled);
    expect((await appointments.list(AppointmentScope.cancelled)).map((a) => a.id), contains(booked.id));

    // Logout → token dead → 401 ends the session
    await auth.logout();
    ApiException? afterLogout;
    try {
      await profile.me();
    } on ApiException catch (e) {
      afterLogout = e;
    }
    expect(afterLogout?.type, ApiErrorType.unauthorized);
    expect(sessionEnded, isTrue);
  }, skip: liveApi.isEmpty ? 'Set --dart-define=LIVE_API=<api url> to run' : false);
}
