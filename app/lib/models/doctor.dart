import 'json.dart';

/// A weekly working block, e.g. Sunday 08:00–14:00.
class ScheduleBlock {
  const ScheduleBlock({required this.dayOfWeek, required this.startTime, required this.endTime});

  final String dayOfWeek;
  final String startTime; // HH:MM:SS
  final String endTime;

  factory ScheduleBlock.fromJson(Map<String, dynamic> j) => ScheduleBlock(
        dayOfWeek: j['day_of_week'].toString(),
        startTime: j['start_time'].toString(),
        endTime: j['end_time'].toString(),
      );
}

/// Doctor as patients see it: no email, phone or account data (D6).
class Doctor {
  const Doctor({
    required this.id,
    required this.name,
    this.specialization,
    this.workingDays = const [],
    this.schedules = const [],
  });

  final int id;
  final String name;
  final String? specialization;

  /// Working days, e.g. ['Sunday', 'Monday'].
  final List<String> workingDays;

  /// Weekly schedule (detail endpoint only).
  final List<ScheduleBlock> schedules;

  factory Doctor.fromJson(Map<String, dynamic> j) {
    final schedules = asMapList(j['schedules']).map(ScheduleBlock.fromJson).toList();
    final days = (j['working_days'] as List?)?.map((e) => e.toString()).toList() ??
        schedules.map((s) => s.dayOfWeek).toSet().toList();
    return Doctor(
      id: asInt(j['id']),
      name: j['name'].toString(),
      specialization: asStringOrNull(j['specialization']),
      workingDays: days,
      schedules: schedules,
    );
  }
}

/// One bookable time slot on a day.
class Slot {
  const Slot({required this.startTime, required this.endTime, required this.available});

  final String startTime;
  final String endTime;
  final bool available;

  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
        startTime: j['start_time'].toString(),
        endTime: j['end_time'].toString(),
        available: asBool(j['available']),
      );
}

/// `GET /patient/doctors/{id}/availability?date=`
class DayAvailability {
  const DayAvailability({required this.date, required this.dayOfWeek, required this.working, required this.slots});

  final String date;
  final String dayOfWeek;
  final bool working;
  final List<Slot> slots;

  List<Slot> get freeSlots => slots.where((s) => s.available).toList();

  factory DayAvailability.fromJson(Map<String, dynamic> j) => DayAvailability(
        date: j['date'].toString(),
        dayOfWeek: j['day_of_week'].toString(),
        working: asBool(j['working']),
        slots: asMapList(j['slots']).map(Slot.fromJson).toList(),
      );
}

/// A date with at least one free slot (`available-dates`).
class AvailableDate {
  const AvailableDate({required this.date, required this.dayOfWeek, required this.freeSlots});

  final String date;
  final String dayOfWeek;
  final int freeSlots;

  factory AvailableDate.fromJson(Map<String, dynamic> j) => AvailableDate(
        date: j['date'].toString(),
        dayOfWeek: j['day_of_week'].toString(),
        freeSlots: asInt(j['free_slots']),
      );
}
