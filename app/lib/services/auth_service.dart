import '../core/network/api_client.dart';
import '../models/json.dart';
import '../models/patient.dart';

/// `/patient/auth/*` endpoints.
class AuthService {
  AuthService(this._api);
  final ApiClient _api;

  Future<AuthSession> register({
    required String fullName,
    required String password,
    String? phone,
    String? email,
    String? gender,
    String? dob,
    String? address,
  }) async {
    final res = await _api.post('/patient/auth/register', {
      'full_name': fullName,
      'password': password,
      'phone': ?_blankToNull(phone),
      'email': ?_blankToNull(email),
      'gender': ?_blankToNull(gender),
      'dob': ?_blankToNull(dob),
      'address': ?_blankToNull(address),
    });
    return AuthSession.fromJson(asMap(res));
  }

  /// Connect an existing clinic record (D2).
  Future<AuthSession> claim({
    required String patientCode,
    required String dob,
    required String phone,
    required String password,
    String? email,
  }) async {
    final res = await _api.post('/patient/auth/claim', {
      'patient_code': patientCode.trim(),
      'dob': dob,
      'phone': phone,
      'password': password,
      'email': ?_blankToNull(email),
    });
    return AuthSession.fromJson(asMap(res));
  }

  /// [login] is a phone number or an email address (D1).
  Future<AuthSession> login(String login, String password) async {
    final res = await _api.post('/patient/auth/login', {'login': login.trim(), 'password': password});
    return AuthSession.fromJson(asMap(res));
  }

  Future<void> logout() => _api.post('/patient/auth/logout');

  /// Set a new password with the code issued at the clinic (D3).
  Future<String> resetPassword({required String login, required String code, required String newPassword}) async {
    final res = await _api.post('/patient/auth/reset', {
      'login': login.trim(),
      'code': code.trim(),
      'new_password': newPassword,
    });
    return (asMap(res)['message'] ?? 'Your password has been changed.').toString();
  }

  Future<void> changePassword({required String currentPassword, required String newPassword}) =>
      _api.put('/patient/auth/password', {
        'current_password': currentPassword,
        'new_password': newPassword,
      });

  static String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}
