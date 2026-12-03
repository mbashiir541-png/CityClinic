import '../core/network/api_client.dart';
import '../models/json.dart';
import '../models/patient.dart';

/// `/patient/me`. Only phone, email and address are editable (D5).
class ProfileService {
  ProfileService(this._api);
  final ApiClient _api;

  Future<Patient> me() async => Patient.fromJson(asMap(await _api.get('/patient/me')));

  /// Send only the fields that changed; an empty string clears a field.
  Future<Patient> update({String? phone, String? email, String? address}) async {
    final res = await _api.put('/patient/me', {
      'phone': ?phone,
      'email': ?email,
      'address': ?address,
    });
    return Patient.fromJson(asMap(res));
  }
}
