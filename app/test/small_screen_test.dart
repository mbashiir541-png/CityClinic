import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Every finished screen on a small phone (320×568 dp) with larger text.
/// Any layout overflow fails the test.
void main() {
  const me = {
    'id': 1, 'patient_code': 'PAT001', 'full_name': 'Mohamed Abdirahman Ali', 'gender': 'Male',
    'dob': '1995-05-12', 'phone': '0611111111', 'address': 'Bosaso', 'email': 'mohamed.ali@example.com',
    'login_phone': '0611111111',
  };
  final server = FakeServer({
    'GET /patient/me': (_) => json(me, 200),
    'GET /patient/appointments': (_) => json({
          'data': [
            {
              'id': 5, 'doctor_id': 1, 'doctor_name': 'Dr. Abdullahi Mohamed Hassan', 'specialization': 'Obstetrics and Gynaecology',
              'appointment_date': '2026-11-29', 'start_time': '09:00:00', 'end_time': '09:30:00',
              'status': 'Scheduled', 'can_cancel': true, 'cancel_deadline': '2026-11-29 07:00:00',
            },
          ],
        }, 200),
    'GET /patient/doctors': (_) => json({
          'data': [
            {'id': 1, 'name': 'Dr. Abdullahi Mohamed Hassan', 'specialization': 'Obstetrics and Gynaecology',
             'working_days': ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Saturday']},
          ],
        }, 200),
    'GET /patient/appointments/5': (_) => json({
          'id': 5, 'doctor_id': 1, 'doctor_name': 'Dr. Abdullahi Mohamed Hassan', 'specialization': 'Obstetrics and Gynaecology',
          'appointment_date': '2026-11-29', 'start_time': '09:00:00', 'end_time': '09:30:00',
          'status': 'Scheduled', 'can_cancel': false, 'cancel_deadline': '2026-11-29 07:00:00',
        }, 200),
    'GET /patient/doctors/1/available-dates': (_) => json({
          'data': [{'date': '2026-11-29', 'day_of_week': 'Sunday', 'free_slots': 12}],
        }, 200),
    'GET /patient/doctors/1/availability': (_) => json({
          'doctor_id': 1, 'date': '2026-11-29', 'day_of_week': 'Sunday', 'working': true, 'schedule': [],
          'slots': [
            for (var h = 8; h < 14; h++) ...[
              {'start_time': '${h.toString().padLeft(2, '0')}:00:00', 'end_time': '${h.toString().padLeft(2, '0')}:30:00', 'available': h.isEven},
              {'start_time': '${h.toString().padLeft(2, '0')}:30:00', 'end_time': '${(h + 1).toString().padLeft(2, '0')}:00:00', 'available': true},
            ],
          ],
        }, 200),
    'GET /patient/doctors/1': (_) => json({
          'id': 1, 'name': 'Dr. Abdullahi Mohamed Hassan', 'specialization': 'Obstetrics and Gynaecology',
          'schedules': [{'day_of_week': 'Sunday', 'start_time': '08:00:00', 'end_time': '14:00:00'}],
        }, 200),
  });

  Future<void> small(WidgetTester tester) async {
    tester.view.physicalSize = const Size(640, 1136); // 320×568 dp
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('logged-out screens', (tester) async {
    await small(tester);
    final app = await boot(tester, FakeServer({}));
    expect(app.api.token, isNull);
    for (final button in ['Log in', 'Create account', 'Already a patient at City Clinic? Connect your record']) {
      await tapButton(tester, button);
      expect(tester.takeException(), isNull, reason: button);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await tapButton(tester, 'Log in');
    await tapButton(tester, 'Forgot password?');
    expect(tester.takeException(), isNull);
  });

  testWidgets('logged-in screens', (tester) async {
    await small(tester);
    await boot(tester, server, storedToken: 't');
    expect(find.text('Mohamed'), findsOneWidget);
    for (final tab in ['Doctors', 'Profile', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tester.tap(find.text('Doctors').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'View'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly schedule'), findsOneWidget);
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy'), findsOneWidget);
    await tapText(tester, 'Change password');
    expect(tester.takeException(), isNull);
  });

  testWidgets('appointment screens and booking steps', (tester) async {
    await small(tester);
    await boot(tester, server, storedToken: 't');
    await tester.tap(find.text('Appointments').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Sun, 29 Nov 2026').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Online cancellation closed'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tapButton(tester, 'Book appointment');
    await tester.tap(find.text('Dr. Abdullahi Mohamed Hassan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sunday, 29 November'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, '08:30'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm booking'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
