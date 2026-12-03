import 'json.dart';

enum AppointmentStatus { scheduled, completed, cancelled, noShow, unknown }

AppointmentStatus parseStatus(String s) => switch (s) {
      'Scheduled' => AppointmentStatus.scheduled,
      'Completed' => AppointmentStatus.completed,
      'Cancelled' => AppointmentStatus.cancelled,
      'No-Show' => AppointmentStatus.noShow,
      _ => AppointmentStatus.unknown,
    };

/// Tabs on My Appointments (D9).
enum AppointmentScope {
  upcoming('upcoming'),
  past('past'),
  cancelled('cancelled');

  const AppointmentScope(this.value);
  final String value;
}

class Appointment {
  const Appointment({
    required this.id,
    required this.doctorId,
    required this.doctorName,
    this.specialization,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.statusText,
    required this.canCancel,
    this.cancelDeadline,
  });

  final int id;
  final int doctorId;
  final String doctorName;
  final String? specialization;

  /// Clinic-local date `YYYY-MM-DD` and times `HH:MM:SS` (D8: shown as given).
  final String date;
  final String startTime;
  final String endTime;

  /// Status exactly as the API sends it (Scheduled, Completed, …).
  final String statusText;
  final bool canCancel;
  final String? cancelDeadline;

  AppointmentStatus get status => parseStatus(statusText);

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: asInt(j['id']),
        doctorId: asInt(j['doctor_id']),
        doctorName: j['doctor_name'].toString(),
        specialization: asStringOrNull(j['specialization']),
        date: j['appointment_date'].toString(),
        startTime: j['start_time'].toString(),
        endTime: j['end_time'].toString(),
        statusText: j['status'].toString(),
        canCancel: asBool(j['can_cancel']),
        cancelDeadline: asStringOrNull(j['cancel_deadline']),
      );
}
