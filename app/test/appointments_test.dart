import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const _me = {
  'id': 1, 'patient_code': 'PAT001', 'full_name': 'Mohamed Ali', 'gender': 'Male', 'dob': '1995-05-12',
  'phone': '0611111111', 'address': 'Bosaso', 'email': null, 'login_phone': '0611111111',
};

Map<String, dynamic> appt(int id, {String status = 'Scheduled', bool canCancel = true, String date = '2026-11-29'}) => {
      'id': id, 'doctor_id': 1, 'doctor_name': 'Dr. Ahmed', 'specialization': 'General Medicine',
      'appointment_date': date, 'start_time': '13:30:00', 'end_time': '14:00:00',
      'status': status, 'can_cancel': canCancel, 'cancel_deadline': '$date 11:30:00',
    };

Map<String, dynamic> slots(List<bool> available) => {
      'doctor_id': 1, 'date': '2026-11-29', 'day_of_week': 'Sunday', 'working': true, 'schedule': [],
      'slots': [
        for (var i = 0; i < available.length; i++)
          {
            'start_time': '${(8 + i ~/ 2).toString().padLeft(2, '0')}:${i.isEven ? '00' : '30'}:00',
            'end_time': '${(8 + (i + 1) ~/ 2).toString().padLeft(2, '0')}:${i.isEven ? '30' : '00'}:00',
            'available': available[i],
          },
      ],
    };

const _doctors = {
  'data': [
    {'id': 1, 'name': 'Dr. Ahmed', 'specialization': 'General Medicine', 'working_days': ['Sunday', 'Monday']},
    {'id': 2, 'name': 'Dr. No Hours', 'specialization': null, 'working_days': []},
  ],
};

const _dates = {
  'data': [
    {'date': '2026-11-29', 'day_of_week': 'Sunday', 'free_slots': 3},
    {'date': '2026-11-30', 'day_of_week': 'Monday', 'free_slots': 12},
  ],
};

void main() {
  group('Book appointment', () {
    testWidgets('doctor → date → time → review → confirm', (tester) async {
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': []}, 200),
        'GET /patient/doctors': (_) => json(_doctors, 200),
        'GET /patient/doctors/1/available-dates': (_) => json(_dates, 200),
        'GET /patient/doctors/1/availability': (_) => json(slots([false, true, true]), 200),
        'POST /patient/appointments': (b) => json({...appt(77), 'start_time': '08:30:00', 'end_time': '09:00:00'}, 201),
        'GET /patient/appointments/77': (_) => json({...appt(77), 'start_time': '08:30:00', 'end_time': '09:00:00'}, 200),
      });
      await boot(tester, server, storedToken: 't');
      await tapButton(tester, 'Book appointment');

      // Step 1: only doctors with working hours
      expect(find.text('Step 1 of 4'), findsOneWidget);
      expect(find.text('Dr. No Hours'), findsNothing);
      await tester.tap(find.text('Dr. Ahmed'));
      await tester.pumpAndSettle();

      // Step 2: dates from available-dates
      expect(find.text('Choose a date'), findsOneWidget);
      expect(find.text('Sunday, 29 November'), findsOneWidget);
      expect(find.text('12 free times'), findsOneWidget);
      await tester.tap(find.text('Sunday, 29 November'));
      await tester.pumpAndSettle();
      expect(server.queries['GET /patient/doctors/1/availability']?['date'], '2026-11-29');

      // Step 3: taken slot cannot be chosen
      final taken = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '08:00'));
      expect(taken.onSelected, isNull);
      await tester.tap(find.widgetWithText(ChoiceChip, '08:30'));
      await tester.pumpAndSettle();

      // Step 4: review
      expect(find.text('Review and confirm'), findsOneWidget);
      expect(find.text('08:30 – 09:00'), findsOneWidget);
      await tapButton(tester, 'Confirm booking');
      expect(server.bodies['POST /patient/appointments'],
          {'doctor_id': 1, 'appointment_date': '2026-11-29', 'start_time': '08:30:00'});

      // Lands on the new appointment's details
      expect(find.text('Appointment'), findsOneWidget);
      expect(find.text('Cancel appointment'), findsOneWidget);
      expect(find.textContaining('Appointment booked for Sun, 29 Nov 2026 at 08:30'), findsOneWidget);
    });

    testWidgets('slot taken meanwhile → back to times with message and fresh slots', (tester) async {
      var availabilityCalls = 0;
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': []}, 200),
        'GET /patient/doctors': (_) => json(_doctors, 200),
        'GET /patient/doctors/1': (_) => json({
              ..._doctors['data']![0],
              'schedules': [{'day_of_week': 'Sunday', 'start_time': '08:00:00', 'end_time': '14:00:00'}],
            }, 200),
        'GET /patient/doctors/1/available-dates': (_) => json(_dates, 200),
        // Second load: 08:30 has been taken by someone else
        'GET /patient/doctors/1/availability': (_) =>
            json(slots(++availabilityCalls == 1 ? [true, true, true] : [true, false, true]), 200),
        'POST /patient/appointments': (_) => json({
              'error': 'This appointment cannot be booked.',
              'errors': {'start_time': 'Sorry, this time was just taken. Please choose another time.'},
            }, 422),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Doctors').last); // bottom navigation
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'View').first);
      await tester.pumpAndSettle();
      await tapButton(tester, 'Book with this doctor');

      // Preselected doctor: starts at the date step
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await tester.tap(find.text('Sunday, 29 November'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '08:30'));
      await tester.pumpAndSettle();
      await tapButton(tester, 'Confirm booking');

      expect(find.text('Choose a time'), findsOneWidget);
      expect(find.text('Sorry, this time was just taken. Please choose another time.'), findsOneWidget);
      expect(availabilityCalls, 2);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '08:30')).onSelected, isNull);

      // Pick another time and the back button walks back through the steps
      await tester.tap(find.widgetWithText(ChoiceChip, '09:00'));
      await tester.pumpAndSettle();
      expect(find.text('Review and confirm'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a time'), findsOneWidget);
    });

    testWidgets('no free days → look further ahead', (tester) async {
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': []}, 200),
        'GET /patient/doctors': (_) => json(_doctors, 200),
        'GET /patient/doctors/1/available-dates': (_) => json({'data': []}, 200),
      });
      await boot(tester, server, storedToken: 't');
      await tapButton(tester, 'Book appointment');
      await tester.tap(find.text('Dr. Ahmed'));
      await tester.pumpAndSettle();
      expect(find.text('No free days'), findsOneWidget);
      expect(server.queries['GET /patient/doctors/1/available-dates']?['days'], '14');
      await tapButton(tester, 'Look further ahead');
      expect(server.queries['GET /patient/doctors/1/available-dates']?['days'], '60');
    });
  });

  group('My appointments', () {
    testWidgets('three tabs, each from its own scope', (tester) async {
      late final FakeServer server;
      server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => switch (server.queries['GET /patient/appointments']?['scope']) {
              'upcoming' => json({'data': [appt(1)]}, 200),
              'past' => json({'data': [appt(2, status: 'No-Show', canCancel: false, date: '2026-11-01')]}, 200),
              _ => json({'data': []}, 200),
            },
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Appointments').last);
      await tester.pumpAndSettle();
      expect(find.text('Scheduled'), findsOneWidget);

      await tester.tap(find.text('Past'));
      await tester.pumpAndSettle();
      expect(find.text('No-Show'), findsOneWidget);

      await tester.tap(find.text('Cancelled'));
      await tester.pumpAndSettle();
      expect(find.text('No cancelled appointments'), findsOneWidget);
    });
  });

  group('Appointment details', () {
    testWidgets('cancel with confirmation; lists refresh', (tester) async {
      var cancelled = false;
      var upcomingLoads = 0;
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) {
          upcomingLoads++;
          return json({'data': cancelled ? [] : [appt(5)]}, 200);
        },
        'GET /patient/appointments/5': (_) =>
            json(cancelled ? appt(5, status: 'Cancelled', canCancel: false) : appt(5), 200),
        'PATCH /patient/appointments/5/cancel': (_) {
          cancelled = true;
          return json(appt(5, status: 'Cancelled', canCancel: false), 200);
        },
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Sun, 29 Nov 2026')); // Home's next appointment card
      await tester.pumpAndSettle();

      await tapButton(tester, 'Cancel appointment');
      expect(find.text('Cancel appointment?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel')); // keep it
      await tester.pumpAndSettle();
      expect(server.calls, isNot(contains('PATCH /patient/appointments/5/cancel')));

      final loadsBefore = upcomingLoads;
      await tapButton(tester, 'Cancel appointment');
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel appointment'));
      await tester.pumpAndSettle();
      expect(server.calls, contains('PATCH /patient/appointments/5/cancel'));
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Book a new time'), findsOneWidget);
      expect(find.text('Your appointment was cancelled.'), findsOneWidget);
      expect(upcomingLoads, greaterThan(loadsBefore)); // Home reloaded in the background
    });

    testWidgets('past the cutoff: no cancel button, explains why', (tester) async {
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': [appt(5, canCancel: false)]}, 200),
        'GET /patient/appointments/5': (_) => json(appt(5, canCancel: false), 200),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Sun, 29 Nov 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel appointment'), findsNothing);
      expect(find.textContaining('Online cancellation closed on Sun, 29 Nov 2026 at 11:30'), findsOneWidget);
    });

    testWidgets('server refuses the cancel (cutoff passed meanwhile)', (tester) async {
      var refused = false;
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': [appt(5)]}, 200),
        'GET /patient/appointments/5': (_) => json(appt(5, canCancel: !refused), 200),
        'PATCH /patient/appointments/5/cancel': (_) {
          refused = true;
          return json({'error': 'Appointments can only be cancelled up to 2 hours before they start. Please call the clinic.'}, 422);
        },
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Sun, 29 Nov 2026'));
      await tester.pumpAndSettle();
      await tapButton(tester, 'Cancel appointment');
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel appointment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('only be cancelled up to 2 hours'), findsOneWidget);
      expect(find.text('Cancel appointment'), findsNothing); // refreshed: no longer cancellable
    });

    testWidgets("someone else's / unknown appointment → not found", (tester) async {
      final server = FakeServer({
        'GET /patient/me': (_) => json(_me, 200),
        'GET /patient/appointments': (_) => json({'data': [appt(5)]}, 200),
        'GET /patient/appointments/5': (_) => json({'error': 'Appointment not found.'}, 404),
      });
      await boot(tester, server, storedToken: 't');
      await tester.tap(find.text('Sun, 29 Nov 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Appointment not found'), findsOneWidget);
    });
  });
}
