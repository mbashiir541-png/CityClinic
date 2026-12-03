import 'package:flutter/foundation.dart';

import '../core/errors/api_exception.dart';
import '../core/network/api_client.dart';
import '../models/patient.dart';
import '../services/auth_service.dart';
import '../services/profile_service.dart';
import '../services/token_storage.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

/// Session state for the whole app (BLUEPRINT.md 5.5).
///
/// The router listens to this to guard screens. Any 401 on an authenticated
/// request (reported by [ApiClient.onUnauthorized]) ends the session.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required this._api,
    required AuthService authService,
    required ProfileService profileService,
    required this._storage,
  })  : _auth = authService,
        _profile = profileService {
    _api.onUnauthorized = _sessionEnded;
  }

  final ApiClient _api;
  final AuthService _auth;
  final ProfileService _profile;
  final TokenStorage _storage;

  AuthStatus _status = AuthStatus.unknown;
  Patient? _patient;
  ApiException? _startupError;
  bool _sessionExpired = false;

  AuthStatus get status => _status;
  Patient? get patient => _patient;

  /// Set when the startup session check failed for a reason other than an
  /// invalid session (e.g. no network). The splash screen shows it with Retry.
  ApiException? get startupError => _startupError;

  /// True right after the server ended the session; the login screen shows a
  /// one-time notice. Read it with [consumeSessionExpired].
  bool get sessionExpired => _sessionExpired;

  bool consumeSessionExpired() {
    final v = _sessionExpired;
    _sessionExpired = false;
    return v;
  }

  /// Splash: restore a stored session if it is still valid.
  Future<void> restoreSession() async {
    _startupError = null;
    _status = AuthStatus.unknown;
    notifyListeners();

    final token = await _storage.read();
    if (token == null || token.isEmpty) {
      _setLoggedOut();
      return;
    }
    _api.token = token;
    try {
      _patient = await _profile.me();
      _status = AuthStatus.authenticated;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.type == ApiErrorType.unauthorized || e.type == ApiErrorType.forbidden) {
        await _clearSession();
        _setLoggedOut();
      } else {
        // Keep the stored token: the server may just be unreachable.
        _api.token = null;
        _startupError = e;
        notifyListeners();
      }
    } catch (_) {
      // Unexpected response shape etc.: never leave the splash spinning.
      _api.token = null;
      _startupError = ApiException(ApiErrorType.server, ApiException.serverMessage);
      notifyListeners();
    }
  }

  Future<void> login(String login, String password, {required bool remember}) async {
    final session = await _auth.login(login, password);
    await _startSession(session, remember: remember);
  }

  Future<void> register({
    required String fullName,
    required String password,
    String? phone,
    String? email,
    String? gender,
    String? dob,
    String? address,
  }) async {
    final session = await _auth.register(
      fullName: fullName,
      password: password,
      phone: phone,
      email: email,
      gender: gender,
      dob: dob,
      address: address,
    );
    await _startSession(session, remember: true);
  }

  Future<void> claim({
    required String patientCode,
    required String dob,
    required String phone,
    required String password,
    String? email,
  }) async {
    final session = await _auth.claim(
      patientCode: patientCode,
      dob: dob,
      phone: phone,
      password: password,
      email: email,
    );
    await _startSession(session, remember: true);
  }

  /// Logs out locally even if the server call fails (BLUEPRINT.md screen 14).
  Future<void> logout() async {
    try {
      await _auth.logout();
    } on ApiException {
      // Token already invalid or server unreachable: still log out locally.
    }
    await _clearSession();
    _setLoggedOut();
  }

  /// After a profile edit.
  void updatePatient(Patient patient) {
    _patient = patient;
    notifyListeners();
  }

  Future<void> _startSession(AuthSession session, {required bool remember}) async {
    _api.token = session.token;
    if (remember) {
      await _storage.write(session.token);
    } else {
      await _storage.clear(); // memory only for this run
    }
    _patient = session.patient;
    _sessionExpired = false;
    _startupError = null;
    _status = AuthStatus.authenticated;
    notifyListeners();
  }

  void _sessionEnded() {
    if (_status != AuthStatus.authenticated) return;
    _sessionExpired = true;
    _clearSession();
    _setLoggedOut();
  }

  Future<void> _clearSession() async {
    _api.token = null;
    _patient = null;
    await _storage.clear();
  }

  void _setLoggedOut() {
    _status = AuthStatus.unauthenticated;
    _patient = null;
    notifyListeners();
  }
}
