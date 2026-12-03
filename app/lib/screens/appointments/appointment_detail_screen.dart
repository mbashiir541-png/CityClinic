import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badge.dart';
import '../../models/appointment.dart';
import '../../navigation/app_router.dart';
import '../../providers/appointments_provider.dart';
import '../../services/appointment_service.dart';

/// Screen 11: all details; Cancel only when the API says `can_cancel`
/// (D4: Scheduled and more than 2 hours away), with a confirmation.
class AppointmentDetailScreen extends StatelessWidget {
  const AppointmentDetailScreen({super.key, required this.appointmentId});
  final int? appointmentId;

  @override
  Widget build(BuildContext context) {
    final service = context.read<AppointmentService>();
    final id = appointmentId;
    return Scaffold(
      appBar: AppBar(title: const Text('Appointment')),
      body: id == null
          ? const _NotFound()
          : AsyncLoader<Appointment?>(
              load: () async {
                try {
                  return await service.detail(id);
                } on ApiException catch (e) {
                  if (e.type == ApiErrorType.notFound)
                    return null; // not this patient's, or gone
                  rethrow;
                }
              },
              builder: (context, a, reload) => a == null
                  ? const _NotFound()
                  : _Detail(appointment: a, reload: reload),
            ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => const EmptyView(
    icon: Icons.event_busy_outlined,
    title: 'Appointment not found',
    message:
        'This appointment does not exist or is not linked to your account.',
  );
}

class _Detail extends StatefulWidget {
  const _Detail({required this.appointment, required this.reload});
  final Appointment appointment;
  final Future<void> Function() reload;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  bool _cancelling = false;
  String? _error;

  Future<void> _cancel() async {
    final a = widget.appointment;
    final ok = await confirmDialog(
      context,
      title: 'Cancel appointment?',
      message:
          'Your appointment with ${a.doctorName} on ${formatDate(a.date)} at ${formatTime(a.startTime)} '
          'will be cancelled and the time given to someone else.',
      confirmLabel: 'Cancel appointment',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _cancelling = true;
      _error = null;
    });
    try {
      await context.read<AppointmentService>().cancel(a.id);
      if (!mounted) return;
      context.read<AppointmentsProvider>().changed();
      showSuccess('Your appointment was cancelled.');
      await widget.reload(); // show the new status from the server
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      await widget
          .reload(); // e.g. the cutoff passed meanwhile: refresh can_cancel
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = ApiException.serverMessage);
      await widget.reload(); // show the real status from the server
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appointment;
    final text = Theme.of(context).textTheme;
    final isScheduled = a.status == AppointmentStatus.scheduled;
    return MaxWidth(
      child: RefreshableList(
        onRefresh: widget.reload,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatDateLong(a.date),
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      StatusBadge(a.statusText),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    formatTimeRange(a.startTime, a.endTime),
                    style: text.titleMedium,
                  ),
                  Text(
                    formatDate(a.date),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Divider(height: AppSpacing.xl),
                  Row(
                    children: [
                      DoctorAvatar(a.doctorName),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.doctorName,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (a.specialization != null)
                              Text(
                                a.specialization!,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            context.push(Routes.doctor(a.doctorId)),
                        child: const Text('Doctor'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Times are clinic time. Please arrive a few minutes early.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_error != null) ...[
            ErrorBanner(_error!),
            const SizedBox(height: AppSpacing.md),
          ],
          if (a.canCancel)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
              ),
              onPressed: _cancelling ? null : _cancel,
              icon: _cancelling
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.event_busy_outlined),
              label: const Text('Cancel appointment'),
            )
          else if (isScheduled)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.noShow.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppSpacing.radius),
              ),
              child: Text(
                a.cancelDeadline == null
                    ? 'This appointment can no longer be cancelled in the app. Please call the clinic.'
                    : 'Online cancellation closed on ${formatDateTime(a.cancelDeadline)}. '
                          'To cancel or change it now, please call the clinic.',
              ),
            ),
          if (a.status == AppointmentStatus.cancelled) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: () => context.push(Routes.book(doctorId: a.doctorId)),
              icon: const Icon(Icons.event_available),
              label: const Text('Book a new time'),
            ),
          ],
        ],
      ),
    );
  }
}
