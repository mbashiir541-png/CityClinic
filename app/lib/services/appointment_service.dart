import '../core/network/api_client.dart';
import '../models/appointment.dart';
import '../models/json.dart';

/// `/patient/appointments/*`, always the logged-in patient's own.
class AppointmentService {
  AppointmentService(this._api);
  final ApiClient _api;

  Future<List<Appointment>> list(AppointmentScope scope) async {
    final res = asMap(await _api.get('/patient/appointments', query: {'scope': scope.value}));
    return asMapList(res['data']).map(Appointment.fromJson).toList();
  }

  Future<Appointment> detail(int id) async =>
      Appointment.fromJson(asMap(await _api.get('/patient/appointments/$id')));

  /// The server computes the end time and makes the final booking decision.
  /// A taken slot comes back as ApiException(validation) with `start_time`.
  Future<Appointment> book({required int doctorId, required String date, required String startTime}) async =>
      Appointment.fromJson(asMap(await _api.post('/patient/appointments', {
        'doctor_id': doctorId,
        'appointment_date': date,
        'start_time': startTime,
      })));

  Future<Appointment> cancel(int id) async =>
      Appointment.fromJson(asMap(await _api.patch('/patient/appointments/$id/cancel')));
}
