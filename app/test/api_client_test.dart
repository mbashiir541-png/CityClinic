import 'dart:async';
import 'dart:convert';

import 'package:cityclinic_patient/core/errors/api_exception.dart';
import 'package:cityclinic_patient/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ApiClient clientFor(http.Response Function(http.Request) handler, {Duration? timeout}) => ApiClient(
      httpClient: MockClient((req) async => handler(req)),
      baseUrl: 'http://api.test/api.php',
      timeout: timeout,
    );

http.Response json(Object body, int status) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Future<ApiException> errorOf(Future<dynamic> f) async {
  try {
    await f;
  } on ApiException catch (e) {
    return e;
  }
  fail('expected ApiException');
}

void main() {
  test('sends token, JSON body and query, returns decoded JSON', () async {
    late http.Request seen;
    final api = clientFor((req) {
      seen = req;
      return json({'ok': true}, 200);
    })
      ..token = 't0k';

    final res = await api.post('/patient/appointments', {'doctor_id': 1});
    expect(res, {'ok': true});
    expect(seen.url.toString(), 'http://api.test/api.php/patient/appointments');
    expect(seen.headers['Authorization'], 'Bearer t0k');
    expect(seen.headers['X-Auth-Token'], 't0k');
    expect(jsonDecode(seen.body), {'doctor_id': 1});

    await api.get('/patient/doctors', query: {'q': 'ahmed', 'empty': '', 'none': null});
    expect(seen.url.query, 'q=ahmed'); // empty and null params are dropped
  });

  test('204 returns null', () async {
    final api = clientFor((_) => http.Response('', 204));
    expect(await api.post('/patient/auth/logout'), isNull);
  });

  test('422 keeps the server message and field errors', () async {
    final api = clientFor((_) => json({
          'error': 'This appointment cannot be booked.',
          'errors': {'start_time': 'Sorry, this time was just taken. Please choose another time.'},
        }, 422));
    final e = await errorOf(api.post('/patient/appointments', {}));
    expect(e.type, ApiErrorType.validation);
    expect(e.message, 'This appointment cannot be booked.');
    expect(e.fieldError('start_time'), contains('just taken'));
  });

  test('status codes map to types', () async {
    const cases = {
      401: ApiErrorType.unauthorized,
      403: ApiErrorType.forbidden,
      404: ApiErrorType.notFound,
      409: ApiErrorType.conflict,
      429: ApiErrorType.tooManyAttempts,
      500: ApiErrorType.server,
    };
    for (final entry in cases.entries) {
      final api = clientFor((_) => json({'error': 'msg ${entry.key}'}, entry.key));
      final e = await errorOf(api.get('/x'));
      expect(e.type, entry.value, reason: 'HTTP ${entry.key}');
    }
  });

  test('5xx never shows raw server text', () async {
    final api = clientFor((_) => json({'error': 'Database error.', 'reason': 'SQLSTATE[42S02] ...'}, 500));
    final e = await errorOf(api.get('/x'));
    expect(e.message, ApiException.serverMessage);
    expect(e.isRetryable, isTrue);
  });

  test('non-JSON response is a server error', () async {
    final api = clientFor((_) => http.Response('<b>Fatal error</b>', 200));
    final e = await errorOf(api.get('/x'));
    expect(e.type, ApiErrorType.server);
  });

  test('connection failure and timeout are network errors', () async {
    final down = ApiClient(
      httpClient: MockClient((_) => throw http.ClientException('Connection refused')),
      baseUrl: 'http://api.test',
    );
    expect((await errorOf(down.get('/x'))).type, ApiErrorType.network);

    final slow = ApiClient(
      httpClient: MockClient((_) => Completer<http.Response>().future), // never completes
      baseUrl: 'http://api.test',
      timeout: const Duration(milliseconds: 50),
    );
    final e = await errorOf(slow.get('/x'));
    expect(e.type, ApiErrorType.network);
    expect(e.message, ApiException.networkMessage);
  });

  test('401 with a token ends the session; 401 without a token (wrong password) does not', () async {
    var ended = 0;
    final api = clientFor((_) => json({'error': 'Wrong phone/email or password.'}, 401))
      ..onUnauthorized = () => ended++;

    await errorOf(api.post('/patient/auth/login', {}));
    expect(ended, 0);

    api.token = 'expired';
    await errorOf(api.get('/patient/me'));
    expect(ended, 1);
  });
}
