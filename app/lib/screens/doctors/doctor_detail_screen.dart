import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/state_views.dart';
import '../../models/doctor.dart';
import '../../navigation/app_router.dart';
import '../../services/doctor_service.dart';

const _week = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

/// Screen 8: name, specialization, weekly schedule, Book button.
/// Shows only what the API provides (no photos, bios or contact details, D6).
class DoctorDetailScreen extends StatelessWidget {
  const DoctorDetailScreen({super.key, required this.doctorId});
  final int? doctorId;

  @override
  Widget build(BuildContext context) {
    final service = context.read<DoctorService>();
    final id = doctorId;
    return Scaffold(
      appBar: AppBar(title: const Text('Doctor')),
      body: id == null
          ? const _NotFound()
          : AsyncLoader<Doctor?>(
              load: () async {
                try {
                  return await service.detail(id);
                } on ApiException catch (e) {
                  if (e.type == ApiErrorType.notFound)
                    return null; // inactive or unknown
                  rethrow;
                }
              },
              builder: (context, doctor, reload) => doctor == null
                  ? const _NotFound()
                  : _DoctorDetail(doctor: doctor, reload: reload),
            ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => const EmptyView(
    icon: Icons.person_off_outlined,
    title: 'Doctor not available',
    message: 'This doctor is not taking appointments at the moment.',
  );
}

class _DoctorDetail extends StatelessWidget {
  const _DoctorDetail({required this.doctor, required this.reload});
  final Doctor doctor;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasSchedule = doctor.schedules.isNotEmpty;
    return MaxWidth(
      child: Column(
        children: [
          Expanded(
            child: RefreshableList(
              onRefresh: reload,
              children: [
                Center(child: DoctorAvatar(doctor.name, size: 88)),
                const SizedBox(height: AppSpacing.md),
                Text(
                  doctor.name,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (doctor.specialization != null)
                  Text(
                    doctor.specialization!,
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SectionTitle('Weekly schedule'),
                Card(
                  child: Column(
                    children: [
                      for (final day in _week) ...[
                        _DayRow(
                          day: day,
                          blocks: doctor.schedules
                              .where((s) => s.dayOfWeek == day)
                              .toList(),
                        ),
                        if (day != _week.last) const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Times are clinic time.',
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: hasSchedule
                      ? () => context.push(Routes.book(doctorId: doctor.id))
                      : null,
                  icon: const Icon(Icons.event_available),
                  label: Text(
                    hasSchedule
                        ? 'Book with this doctor'
                        : 'No working hours yet',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.blocks});
  final String day;
  final List<ScheduleBlock> blocks;

  @override
  Widget build(BuildContext context) {
    final off = blocks.isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              day,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: off
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          Expanded(
            child: Text(
              off
                  ? 'Off'
                  : blocks
                        .map((b) => formatTimeRange(b.startTime, b.endTime))
                        .join('\n'),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: off
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
