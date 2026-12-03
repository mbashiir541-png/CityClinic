import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

const _me = {
  'id': 1,
  'patient_code': 'PAT001',
  'full_name': 'Mohamed Ali',
  'gender': 'Male',
  'dob': '1995-05-12',
  'phone': '0611111111',
  'address': 'Bosaso',
  'email': null,
  'login_phone': '0611111111',
};

Map<String, dynamic> appt(int id, String date, String start, String end) => {
  'id': id,
  'doctor_id': 1,
  'doctor_name': 'Dr. Ahmed',
  'specialization': 'General Medicine',
  'appointment_date': date,
  'start_time': start,
  'end_time': end,
  'status': 'Scheduled',
  'can_cancel': true,
  'cancel_deadline': '$date 07:00:00',
};

const _doctors = {
  'data': [
    {
      'id': 1,
      'name': 'Dr. Ahmed',
      'specialization': 'General Medicine',
      'working_days': ['Sunday', 'Monday'],
    },
    {
      'id': 2,
      'name': 'Dr. Sahra Ali',
      'specialization': 'Pediatrics',
      'working_days': [],
    },
  ],
};

const _doctor1 = {
  'id': 1,
  'name': 'Dr. Ahmed',
  'specialization': 'General Medicine',
  'schedules': [
    {'day_of_week': 'Sunday', 'start_time': '08:00:00', 'end_time': '14:00:00'},
    {'day_of_week': 'Monday', 'start_time': '08:00:00', 'end_time': '12:00:00'},
    {'day_of_week': 'Monday', 'start_time': '15:00:00', 'end_time': '17:00:00'},
  ],
};

FakeServer serverWith(
  Map<String, http.Response Function(Map<String, dynamic>)> extra,
) => FakeServer({
  'GET /patient/me': (_) => json(_me, 200),
  'GET /patient/appointments': (_) => json({'data': []}, 200),
  ...extra,
});

void main() {
  group('Home', () {
    testWidgets('greeting, next appointment and links', (tester) async {
      await boot(
        tester,
        serverWith({
          'GET /patient/appointments': (_) => json({
            'data': [
              appt(5, '2026-11-29', '09:00:00', '09:30:00'),
              appt(6, '2026-11-30', '10:00:00', '10:30:00'),
            ],
          }, 200),
        }),
        storedToken: 't',
      );
      expect(find.text('Mohamed'), findsOneWidget);
      expect(find.text('Patient code PAT001'), findsOneWidget);
      expect(
        find.text('Sun, 29 Nov 2026'),
        findsOneWidget,
      ); // only the NEXT one
      expect(find.text('09:00 – 09:30'), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Scheduled'), findsOneWidget);

      await tapButton(tester, 'Book appointment');
      expect(
        find.text('Book appointment'),
        findsWidgets,
      ); // booking flow opened
    });

    testWidgets('empty state', (tester) async {
      await boot(tester, serverWith({}), storedToken: 't');
      expect(
        find.text("You don't have any upcoming appointments."),
        findsOneWidget,
      );
    });

    testWidgets('network error → Try again', (tester) async {
      var fail = true;
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) {
          if (fail) throw http.ClientException('Connection refused');
          return json({'data': []}, 200);
        },
      });
      await boot(tester, server, storedToken: 't');
      expect(find.text('No connection'), findsOneWidget);
      fail = false;
      await tapButton(tester, 'Try again');
      expect(
        find.text("You don't have any upcoming appointments."),
        findsOneWidget,
      );
    });
  });

  group('Doctors', () {
    testWidgets('list, search, details with schedule, book', (tester) async {
      late final FakeServer server;
      server = serverWith({
        'GET /patient/doctors': (_) =>
            (server.queries['GET /patient/doctors']?['q'] ?? '').isEmpty
            ? json(_doctors, 200)
            : json({'data': []}, 200),
        'GET /patient/doctors/1': (_) => json(_doctor1, 200),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Doctors').last);
      await tester.pumpAndSettle();

      expect(find.text('Dr. Ahmed'), findsOneWidget);
      expect(find.text('Works Sun, Mon'), findsOneWidget);
      expect(find.text('No working hours set yet'), findsOneWidget);

      // Search goes to the API (debounced)
      await tester.enterText(find.byType(TextField), 'cardio');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(server.queries['GET /patient/doctors']?['q'], 'cardio');
      expect(find.text('No doctors found'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'View').first);
      await tester.pumpAndSettle();
      expect(find.text('Weekly schedule'), findsOneWidget);
      expect(find.text('08:00 – 14:00'), findsOneWidget); // Sunday
      expect(
        find.text('08:00 – 12:00\n15:00 – 17:00'),
        findsOneWidget,
      ); // Monday, two blocks
      expect(find.text('Off'), findsNWidgets(5));

      await tapButton(tester, 'Book with this doctor');
      expect(
        find.text('Book appointment'),
        findsWidgets,
      ); // booking placeholder (Phase 5)
    });

    testWidgets('inactive / unknown doctor', (tester) async {
      final server = serverWith({
        'GET /patient/doctors': (_) => json(_doctors, 200),
        'GET /patient/doctors/2': (_) =>
            json({'error': 'Doctor not found.'}, 404),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Doctors').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'View').last);
      await tester.pumpAndSettle();
      expect(find.text('Doctor not available'), findsOneWidget);
    });
  });

  group('Profile', () {
    testWidgets('read-only clinic fields; only changed fields are sent', (
      tester,
    ) async {
      final server = serverWith({
        'PUT /patient/me': (b) => json({..._me, ...b}, 200),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();

      expect(find.text('PAT001'), findsOneWidget);
      expect(find.textContaining('12 May 1995'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Patient code'),
        findsNothing,
      ); // not editable

      FilledButton save() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save changes'),
      );
      await scrollTo(tester, find.text('Save changes'));
      expect(save().onPressed, isNull); // nothing changed yet

      await enter(tester, 'Address', 'Garowe');
      await tapButton(tester, 'Save changes');
      expect(server.bodies['PUT /patient/me'], {'address': 'Garowe'});
      expect(find.text('Your details were saved.'), findsOneWidget);
    });

    testWidgets('server field error shown under the field', (tester) async {
      final server = serverWith({
        'PUT /patient/me': (_) => json({
          'error': 'Some fields are invalid.',
          'errors': {
            'phone': 'This phone number is already registered. Try logging in instead.',
          },
        }, 422),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();
      await enter(tester, 'Phone number', '0612222222');
      await tapButton(tester, 'Save changes');
      expect(
        find.text(
          'This phone number is already registered. Try logging in instead.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Settings', () {
    testWidgets('account info and change password', (tester) async {
      final server = serverWith({
        'PUT /patient/auth/password': (b) =>
            b['current_password'] == 'Patient@123'
            ? json({'message': 'Password changed.'}, 200)
            : json({
                'error': 'Some fields are invalid.',
                'errors': {
                  'current_password': 'Your current password is wrong.',
                },
              }, 422),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Choose your theme'), findsOneWidget);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Choose your theme'))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Choose your theme'))).brightness,
        Brightness.light,
      );

      expect(find.text('0611111111'), findsOneWidget); // login phone
      expect(find.text('Not set'), findsOneWidget); // no login email
      await scrollTo(tester, find.text('1.0.0'));
      expect(find.text('1.0.0'), findsOneWidget);
      expect(
        find.textContaining('Notification'),
        findsNothing,
      ); // not supported (D10)

      await tapText(tester, 'Change password');
      await enter(tester, 'Current password', 'wrong-one');
      await enter(tester, 'New password', 'NewPass@123');
      await enter(tester, 'Repeat new password', 'NewPass@123');
      await tapButton(tester, 'Change password');
      expect(find.text('Your current password is wrong.'), findsOneWidget);

      await enter(tester, 'Current password', 'Patient@123');
      await tapButton(tester, 'Change password');
      expect(
        find.text('Password changed. Other devices have been logged out.'),
        findsOneWidget,
      );
    });
  });
}
