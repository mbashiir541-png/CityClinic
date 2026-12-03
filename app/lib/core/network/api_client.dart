import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../errors/api_exception.dart';

/// The only place in the app that talks HTTP (BLUEPRINT.md 5.4).
///
/// Adds the bearer token, encodes/decodes JSON, applies a timeout and turns
/// every failure into an [ApiException].
class ApiClient {
  ApiClient({http.Client? httpClient, String? baseUrl, Duration? timeout})
      : _http = httpClient ?? http.Client(),
        baseUrl = baseUrl ?? AppConfig.apiBaseUrl,
        timeout = timeout ?? AppConfig.requestTimeout;

  final http.Client _http;
  final String baseUrl;
  final Duration timeout;

  /// Current patient token, or null when logged out.
  String? token;

  /// Called when an authenticated request gets 401 (session ended).
  void Function()? onUnauthorized;

  Future<dynamic> get(String path, {Map<String, String?>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) =>
      _send('POST', path, body: body);

  Future<dynamic> put(String path, [Object? body]) =>
      _send('PUT', path, body: body);

  Future<dynamic> patch(String path, [Object? body]) =>
      _send('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Uri _uri(String path, Map<String, String?>? query) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.isNotEmpty) q[k] = v;
    });
    final uri = Uri.parse('$baseUrl$path');
    return q.isEmpty ? uri : uri.replace(queryParameters: q);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String?>? query,
    Object? body,
  }) async {
    final sentToken = token;
    final request = http.Request(method, _uri(path, query))
      ..headers['Accept'] = 'application/json';
    if (sentToken != null) {
      request.headers['Authorization'] = 'Bearer $sentToken';
      // Some Apache setups strip Authorization; the API also reads this.
      request.headers['X-Auth-Token'] = sentToken;
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      final streamed = await _http.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw ApiException(ApiErrorType.network, ApiException.networkMessage);
    } catch (_) {
      // http.ClientException, SocketException (mobile), XMLHttpRequest error (web)…
      throw ApiException(ApiErrorType.network, ApiException.networkMessage);
    }

    Object? decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        // Not JSON (PHP fatal error page, proxy page, …)
        throw ApiException(ApiErrorType.server, ApiException.serverMessage,
            statusCode: response.statusCode);
      }
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return decoded;

    final error = ApiException.fromResponse(status, decoded);
    // A 401 on an authenticated call means the session is over. A 401 from
    // login (no token sent) is just a wrong password and must not log out.
    if (error.type == ApiErrorType.unauthorized && sentToken != null) {
      onUnauthorized?.call();
    }
    throw error;
  }
}
