// End-to-end Phase 3 test: the real app on a device/emulator against the REAL
// PHP API. Use a TEST database (it registers a patient). Run with the server
// on the PC (`php -S 127.0.0.1:8000`), then:
//
//   flutter test integration_test/auth_flow_test.dart -d emulator-5554
//
// (10.0.2.2 in the emulator = the PC's localhost; override with
//  --dart-define=API_BASE_URL=... for a real phone.)
import 'dart:convert';
import 'dart:math';

import 'package:cityclinic_patient/app.dart';
import 'package:cityclinic_patient/core/config/app_config.dart';
import 'package:cityclinic_patient/core/network/api_client.dart';
import 'package:cityclinic_patient/providers/auth_provider.dart';
import 'package:cityclinic_patient/services/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

/// Pumps until [finder] matches (real network calls need real time).
Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> enter(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), value);
  await tester.pump();
}

Future<void> tapButton(WidgetTester tester, String text) async {
  final f = find.ancestor(of: find.text(text), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first;
  await tester.ensureVisible(f);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Staff side (what reception does in the web app): issue a reset code.
Future<String> staffIssueResetCode(int patientId) async {
  final base = AppConfig.apiBaseUrl;
  final login = await http.post(Uri.parse('$base/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': 'admin@clinic.com', 'password': 'Admin@123'}));
  final token = jsonDecode(login.body)['token'];
  final res = await http.post(Uri.parse('$base/patients/$patientId/app-reset-code'),
      headers: {'Authorization': 'Bearer $token'});
  expect(res.statusCode, 201, reason: res.body);
  return jsonDecode(res.body)['code'] as String;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phase 3 auth flows against the real API', (tester) async {
    final storage = SecureTokenStorage(); // real Android Keystore storage
    await storage.clear();
    final phone = '0697${100000 + Random().nextInt(899999)}';
    final navBar = find.byType(NavigationBar);

    // ---- 1. Register
    var api = ApiClient();
    await tester.pumpWidget(CityClinicApp(api: api, storage: storage));
    await waitFor(tester, find.text('Create account'));
    await tapButton(tester, 'Create account');
    await waitFor(tester, field('Full name *'));
    await enter(tester, 'Full name *', 'Device Test');
    await enter(tester, 'Phone number', '${phone.substring(0, 4)} ${phone.substring(4)}');
    await enter(tester, 'Password *', 'Patient@123');
    await enter(tester, 'Repeat password *', 'Patient@123');
    await tapButton(tester, 'Create account');
    await waitFor(tester, navBar);
    expect(await storage.read(), isNotNull, reason: 'register keeps the patient signed in');
    final patientId = tester.element(navBar).read<AuthProvider>().patient!.id;

    // ---- 2. "Restart" the app: session restored from secure storage via /patient/me
    await tester.pumpWidget(const SizedBox());
    api = ApiClient();
    await tester.pumpWidget(CityClinicApp(api: api, storage: storage));
    await waitFor(tester, navBar);

    // ---- 3. Log out (with confirmation)
    await tester.tap(find.text('Profile').last);
    await waitFor(tester, find.byTooltip('Settings'));
    await tester.tap(find.byTooltip('Settings'));
    await waitFor(tester, find.text('Privacy'));
    await tester.scrollUntilVisible(find.text('Log out'), 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last);
    await tapButton(tester, 'Log out');
    await waitFor(tester, find.text('Log out?'));
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await waitFor(tester, find.text('Create account'));
    expect(await storage.read(), isNull);

    // ---- 4. Wrong password
    await tapButton(tester, 'Log in');
    await waitFor(tester, find.text('Welcome back'));
    await enter(tester, 'Phone number or email', phone);
    await enter(tester, 'Password', 'wrong-password');
    await tapButton(tester, 'Log in');
    await waitFor(tester, find.text('Wrong phone/email or password.'));

    // ---- 5. Correct password, "Keep me signed in" off → not stored
    await enter(tester, 'Password', 'Patient@123');
    await tester.tap(find.text('Keep me signed in'));
    await tapButton(tester, 'Log in');
    await waitFor(tester, navBar);
    expect(await storage.read(), isNull);

    // ---- 6. Log out, then forgot password with a real clinic-issued code
    await tester.tap(find.text('Profile').last);
    await waitFor(tester, find.byTooltip('Settings'));
    await tester.tap(find.byTooltip('Settings'));
    await waitFor(tester, find.text('Privacy'));
    await tester.scrollUntilVisible(find.text('Log out'), 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last);
    await tapButton(tester, 'Log out');
    await waitFor(tester, find.text('Log out?'));
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await waitFor(tester, find.text('Create account'));

    final code = await staffIssueResetCode(patientId);
    await tapButton(tester, 'Log in');
    await waitFor(tester, find.text('Forgot password?'));
    await tapButton(tester, 'Forgot password?');
    await waitFor(tester, find.text('Set new password'));
    await enter(tester, 'Phone number or email', phone);
    await enter(tester, '6-digit code', code);
    await enter(tester, 'New password', 'NewPatient@1');
    await enter(tester, 'Repeat new password', 'NewPatient@1');
    await tapButton(tester, 'Set new password');
    await waitFor(tester, find.text('Your password has been changed. You can now log in.'));
    await waitFor(tester, find.text('Welcome back'));

    // ---- 7. Log in with the new password
    await enter(tester, 'Phone number or email', phone);
    await enter(tester, 'Password', 'NewPatient@1');
    await tapButton(tester, 'Log in');
    await waitFor(tester, navBar);

    // ---- 8. Server ends the session (token revoked elsewhere) → next request
    //         gets 401 → app returns to Log in and explains why
    final token = api.token!;
    await http.post(Uri.parse('${AppConfig.apiBaseUrl}/patient/auth/logout'),
        headers: {'Authorization': 'Bearer $token'});
    await api.get('/patient/me').catchError((_) => null);
    await waitFor(tester, find.text('Your session has ended. Please log in again.'));
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
