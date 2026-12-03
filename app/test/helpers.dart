// Shared helpers for widget tests that boot the whole app against a fake API.
import 'dart:convert';

import 'package:cityclinic_patient/app.dart';
import 'package:cityclinic_patient/core/network/api_client.dart';
import 'package:cityclinic_patient/services/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(Object body, int status) => http.Response(jsonEncode(body), status);

/// A fake API: `routes['POST /patient/auth/login']` → handler. Records calls.
class FakeServer {
  final calls = <String>[];
  final bodies = <String, Map<String, dynamic>>{};
  final queries = <String, Map<String, String>>{};
  final Map<String, http.Response Function(Map<String, dynamic> body)> routes;
  FakeServer(this.routes);

  Future<http.Response> handle(http.Request req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api.php', '')}';
    calls.add(key);
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    bodies[key] = body;
    queries[key] = req.url.queryParameters;
    final handler = routes[key];
    if (handler == null) return json({'error': 'No endpoint at $key'}, 404);
    return handler(body);
  }
}

Future<({ApiClient api, MemoryTokenStorage storage})> boot(WidgetTester tester, FakeServer server, {String? storedToken}) async {
  tester.view.physicalSize = const Size(1080, 2400); // tall phone so forms fit
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  final storage = MemoryTokenStorage();
  if (storedToken != null) await storage.write(storedToken);
  final api = ApiClient(httpClient: MockClient(server.handle), baseUrl: 'http://api.test/api.php');
  await tester.pumpWidget(CityClinicApp(api: api, storage: storage));
  await tester.pumpAndSettle();
  return (api: api, storage: storage);
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

/// Scrolls the main list until [finder] is built (lists build lazily).
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty) return;
  // The page's vertical list (text fields contain their own horizontal Scrollables).
  final scrollables = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  if (scrollables.evaluate().isEmpty) return;
  await tester.scrollUntilVisible(finder, 200, scrollable: scrollables.last);
}

Future<void> tapText(WidgetTester tester, String text) async {
  await scrollTo(tester, find.text(text));
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Taps a button (not an AppBar title that happens to have the same text).
Future<void> tapButton(WidgetTester tester, String text) async {
  await scrollTo(tester, find.text(text));
  final f = find.ancestor(of: find.text(text), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), value);
  await tester.pump(); // let the form rebuild (e.g. enable Save)
}
