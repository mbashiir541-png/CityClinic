import 'package:intl/intl.dart';

/// Dates/times from the API are clinic-local strings (D8). They are parsed as
/// plain calendar values and never shifted by the phone's time zone.

DateTime? parseDate(String? ymd) {
  if (ymd == null || ymd.length < 10) return null;
  final p = ymd.substring(0, 10).split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// `2026-11-29` → `Sun, 29 Nov 2026`
String formatDate(String? ymd) {
  final d = parseDate(ymd);
  return d == null ? '' : DateFormat('EEE, d MMM y').format(d);
}

/// `2026-11-29` → `Sunday, 29 November`
String formatDateLong(String? ymd) {
  final d = parseDate(ymd);
  return d == null ? '' : DateFormat('EEEE, d MMMM').format(d);
}

/// `09:30:00` → `09:30`
String formatTime(String? hms) => (hms == null || hms.length < 5) ? '' : hms.substring(0, 5);

/// `09:00:00`, `09:30:00` → `09:00 – 09:30`
String formatTimeRange(String start, String end) => '${formatTime(start)} – ${formatTime(end)}';

/// `2026-11-29 07:00:00` → `Sun, 29 Nov 2026 at 07:00`
String formatDateTime(String? ymdHms) {
  if (ymdHms == null || ymdHms.length < 16) return '';
  return '${formatDate(ymdHms.substring(0, 10))} at ${ymdHms.substring(11, 16)}';
}

/// `YYYY-MM-DD` for the API from a calendar date.
String toApiDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Age in whole years on [today].
int? ageFrom(String? dob, {DateTime? today}) {
  final d = parseDate(dob);
  if (d == null) return null;
  final now = today ?? DateTime.now();
  var age = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) age--;
  return age;
}

/// Greeting for the dashboard, based on the phone's local hour.
String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}
