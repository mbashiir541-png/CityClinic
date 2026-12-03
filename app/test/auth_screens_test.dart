import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

const _patient = {
  'id': 9,
  'patient_code': 'PAT009',
  'full_name': 'Amina Warsame',
  'gender': 'Female',
  'dob': '1996-04-02',
  'phone': '0699123456',
  'address': null,
  'email': null,
  'login_phone': '0699123456',
};
const _session = {'token': 'tok-1', 'expires_at': '2026-12-26 10:00:00', 'patient': _patient};

void main() {
  testWidgets('login: validation, wrong password, then success → Home', (tester) async {
    final server = FakeServer({
      'POST /patient/auth/login': (b) => b['password'] == 'Patient@123'
          ? json(_session, 200)
          : json({'error': 'Wrong phone/email or password.'}, 401),
    });
    final app = await boot(tester, server);

    await tapButton(tester, 'Log in');
    expect(find.text('Welcome back'), findsOneWidget);

    // Empty form: local validation, no request
    await tapButton(tester, 'Log in');
    expect(find.text('Enter your phone number or email.'), findsOneWidget);
    expect(server.calls, isEmpty);

    await enter(tester, 'Phone number or email', '0699 123 456');
    await enter(tester, 'Password', 'wrong-pass');
    await tapButton(tester, 'Log in');
    expect(find.text('Wrong phone/email or password.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing); // still logged out

    await enter(tester, 'Password', 'Patient@123');
    await tapButton(tester, 'Log in');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(await app.storage.read(), 'tok-1'); // "Keep me signed in" is on by default
  });

  testWidgets('login with "Keep me signed in" off does not store the token', (tester) async {
    final server = FakeServer({'POST /patient/auth/login': (_) => json(_session, 200)});
    final app = await boot(tester, server);
    await tapButton(tester, 'Log in');
    await enter(tester, 'Phone number or email', 'amina@example.com');
    await enter(tester, 'Password', 'Patient@123');
    await tester.tap(find.text('Keep me signed in'));
    await tapButton(tester, 'Log in');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(await app.storage.read(), isNull);
    expect(app.api.token, 'tok-1'); // still logged in for this run
  });

  testWidgets('password field has a show/hide toggle', (tester) async {
    await boot(tester, FakeServer({}));
    await tapButton(tester, 'Log in');
    EditableText pw() => tester.widget<EditableText>(
        find.descendant(of: field('Password'), matching: find.byType(EditableText)));
    expect(pw().obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(pw().obscureText, isFalse);
  });

  testWidgets('register: server field error shown under the field, then success', (tester) async {
    var attempt = 0;
    final server = FakeServer({
      'POST /patient/auth/register': (_) => ++attempt == 1
          ? json({
              'error': 'Some fields are invalid.',
              'errors': {'phone': 'This phone number is already registered. Try logging in instead.'},
            }, 422)
          : json(_session, 201),
    });
    await boot(tester, server);
    await tapButton(tester, 'Create account');

    // Phone or email required
    await enter(tester, 'Full name *', 'Amina Warsame');
    await enter(tester, 'Password *', 'Patient@123');
    await enter(tester, 'Repeat password *', 'Patient@123');
    await tapButton(tester, 'Create account');
    expect(find.text('Enter a phone number or an email address.'), findsOneWidget);

    await enter(tester, 'Phone number', '0699123456');
    await tapButton(tester, 'Create account');
    expect(find.text('This phone number is already registered. Try logging in instead.'), findsOneWidget);
    expect(server.bodies['POST /patient/auth/register']!['phone'], '0699123456');
    expect(server.bodies['POST /patient/auth/register']!.containsKey('email'), isFalse); // blanks not sent

    await tapButton(tester, 'Create account');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.textContaining('Welcome to City Clinic, Amina'), findsOneWidget);
  });

  testWidgets('register: passwords must match', (tester) async {
    final server = FakeServer({});
    await boot(tester, server);
    await tapButton(tester, 'Create account');
    await enter(tester, 'Full name *', 'A B');
    await enter(tester, 'Phone number', '0699123456');
    await enter(tester, 'Password *', 'Patient@123');
    await enter(tester, 'Repeat password *', 'Patient@124');
    await tapButton(tester, 'Create account');
    expect(find.text("Passwords don't match."), findsOneWidget);
    expect(server.calls, isEmpty);
  });

  testWidgets('claim: mismatch shows the generic message', (tester) async {
    final server = FakeServer({
      'POST /patient/auth/claim': (_) => json({
            'error': "These details don't match our records. Check them, or ask the clinic to update your phone number.",
          }, 422),
    });
    await boot(tester, server);
    await tapButton(tester, 'Already a patient at City Clinic? Connect your record');

    await enter(tester, 'Patient code *', 'pat002');
    await tapButton(tester, 'Connect my record');
    expect(find.text('Date of birth is required.'), findsOneWidget);

    // Pick a date of birth with the picker
    await tester.tap(find.text('Date of birth *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await enter(tester, 'Phone number on file *', '0612222222');
    await enter(tester, 'Choose a password *', 'Patient@123');
    await enter(tester, 'Repeat password *', 'Patient@123');
    await tapButton(tester, 'Connect my record');
    expect(find.textContaining("These details don't match our records"), findsOneWidget);
    expect(server.bodies['POST /patient/auth/claim']!['patient_code'], 'PAT002'); // upper-cased
    expect(server.bodies['POST /patient/auth/claim']!['dob'], matches(RegExp(r'^\d{4}-\d{2}-15$')));
  });

  testWidgets('forgot password: explains the clinic code, success → Log in', (tester) async {
    final server = FakeServer({
      'POST /patient/auth/reset': (b) => b['code'] == '123456'
          ? json({'message': 'Your password has been changed. You can now log in.'}, 200)
          : json({
              'error': 'This code is invalid or has expired. Please ask the clinic for a new code.',
              'errors': {'code': 'This code is invalid or has expired. Please ask the clinic for a new code.'},
            }, 422),
    });
    await boot(tester, server);
    await tapButton(tester, 'Log in');
    await tapButton(tester, 'Forgot password?');
    expect(find.textContaining('never sent by email or SMS'), findsOneWidget);
    expect(find.textContaining('reception or call'), findsNothing); // no CLINIC_PHONE → no invented number

    await enter(tester, 'Phone number or email', '0699123456');
    await enter(tester, '6-digit code', '000000');
    await enter(tester, 'New password', 'NewPass@123');
    await enter(tester, 'Repeat new password', 'NewPass@123');
    await tapButton(tester, 'Set new password');
    // Shown once, under the code field
    expect(find.text('This code is invalid or has expired. Please ask the clinic for a new code.'), findsOneWidget);

    await enter(tester, '6-digit code', '123456');
    await tapButton(tester, 'Set new password');
    expect(find.text('Welcome back'), findsOneWidget); // on Log in
    expect(find.text('Your password has been changed. You can now log in.'), findsOneWidget);
  });

  testWidgets('logout asks first, then clears the session', (tester) async {
    final server = FakeServer({
      'POST /patient/auth/login': (_) => json(_session, 200),
      'POST /patient/auth/logout': (_) => http.Response('', 204),
      'GET /patient/me': (_) => json(_patient, 200),
    });
    final app = await boot(tester, server);
    await tapButton(tester, 'Log in');
    await enter(tester, 'Phone number or email', '0699123456');
    await enter(tester, 'Password', 'Patient@123');
    await tapButton(tester, 'Log in');

    await tapText(tester, 'Profile');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Log out');
    expect(find.text('Log out?'), findsOneWidget);
    await tapButton(tester, 'Cancel');
    expect(find.byType(NavigationBar), findsOneWidget); // nothing happened

    await tapText(tester, 'Log out');
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(server.calls, contains('POST /patient/auth/logout'));
    expect(find.text('Create account'), findsOneWidget); // back on Welcome
    expect(await app.storage.read(), isNull);
    expect(app.api.token, isNull);
  });

  testWidgets('a 401 during use ends the session and explains it on Log in', (tester) async {
    final server = FakeServer({
      'POST /patient/auth/login': (_) => json(_session, 200),
      'GET /patient/me': (_) => json({'error': 'Your session has expired. Please log in again.'}, 401),
    });
    final app = await boot(tester, server);
    await tapButton(tester, 'Log in');
    await enter(tester, 'Phone number or email', '0699123456');
    await enter(tester, 'Password', 'Patient@123');
    await tapButton(tester, 'Log in');
    expect(find.byType(NavigationBar), findsOneWidget);

    // Any screen's request hitting 401 (simulated directly on the client)
    await app.api.get('/patient/me').catchError((_) => null);
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Your session has ended. Please log in again.'), findsOneWidget);
    expect(await app.storage.read(), isNull);
  });
}
