import 'dart:convert';

import 'package:cityclinic_patient/app.dart';
import 'package:cityclinic_patient/core/network/api_client.dart';
import 'package:cityclinic_patient/services/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

/// Boots the whole app against a fake API.
Future<MemoryTokenStorage> boot(
  WidgetTester tester, {
  String? storedToken,
  required Future<http.Response> Function(http.Request) server,
}) async {
  final storage = MemoryTokenStorage();
  if (storedToken != null) await storage.write(storedToken);
  final api = ApiClient(httpClient: MockClient(server), baseUrl: 'http://api.test');
  await tester.pumpWidget(CityClinicApp(api: api, storage: storage));
  await tester.pumpAndSettle();
  return storage;
}

http.Response json(Object body, int status) => http.Response(jsonEncode(body), status);

void main() {
  testWidgets('no stored session → Welcome', (tester) async {
    await boot(tester, server: (_) async => fail('no request expected'));
    expect(find.text('Create account'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('valid stored session → Home with bottom navigation', (tester) async {
    await boot(tester, storedToken: 'good', server: (req) async {
      expect(req.headers['Authorization'], 'Bearer good');
      return switch (req.url.path) {
        '/patient/me' => json(_me, 200),
        '/patient/appointments' || '/patient/doctors' => json({'data': []}, 200),
        _ => json({'error': 'not found'}, 404),
      };
    });
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsWidgets);

    // Bottom navigation switches tabs
    await tester.tap(find.text('Doctors').last);
    await tester.pumpAndSettle();
    expect(find.text('No doctors available'), findsOneWidget);
  });

  testWidgets('expired stored session → token cleared, Welcome', (tester) async {
    final storage = await boot(tester, storedToken: 'old',
        server: (_) async => json({'error': 'Your session has expired. Please log in again.'}, 401));
    expect(find.text('Create account'), findsOneWidget);
    expect(await storage.read(), isNull);
  });

  testWidgets('server unreachable → error with retry, token kept', (tester) async {
    var calls = 0;
    final storage = await boot(tester, storedToken: 'good', server: (req) async {
      calls++;
      if (calls == 1) throw http.ClientException('Connection refused');
      return req.url.path == '/patient/me' ? json(_me, 200) : json({'data': []}, 200);
    });
    expect(find.text('No connection'), findsOneWidget);
    expect(await storage.read(), 'good'); // not logged out for a network problem

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('unexpected response at startup → error with retry, not an endless spinner', (tester) async {
    await boot(tester, storedToken: 'good', server: (_) async => json(['not', 'a', 'profile'], 200));
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
