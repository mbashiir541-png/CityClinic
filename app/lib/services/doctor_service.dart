import '../core/network/api_client.dart';
import '../models/doctor.dart';
import '../models/json.dart';

/// `/patient/doctors/*` (active doctors only).
class DoctorService {
  DoctorService(this._api);
  final ApiClient _api;

  Future<List<Doctor>> list({String? search}) async {
    final res = asMap(await _api.get('/patient/doctors', query: {'q': search?.trim()}));
    return asMapList(res['data']).map(Doctor.fromJson).toList();
  }

  Future<Doctor> detail(int id) async => Doctor.fromJson(asMap(await _api.get('/patient/doctors/$id')));

  Future<List<AvailableDate>> availableDates(int doctorId, {String? from, int days = 14}) async {
    final res = asMap(await _api.get('/patient/doctors/$doctorId/available-dates',
        query: {'from': from, 'days': '$days'}));
    return asMapList(res['data']).map(AvailableDate.fromJson).toList();
  }

  Future<DayAvailability> availability(int doctorId, String date) async => DayAvailability.fromJson(
      asMap(await _api.get('/patient/doctors/$doctorId/availability', query: {'date': date})));
}
