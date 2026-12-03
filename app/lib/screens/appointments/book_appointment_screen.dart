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
import '../../models/doctor.dart';
import '../../navigation/app_router.dart';
import '../../providers/appointments_provider.dart';
import '../../services/appointment_service.dart';
import '../../services/doctor_service.dart';

enum _Step { doctor, date, time, review }

/// Screen 9: doctor → date → time → review → confirm.
///
/// Flutter only shows what the API says is free; the API (check_booking())
/// makes the final decision. If the slot is taken between choosing and
/// confirming, the patient is sent back to the time step with fresh slots.
class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({super.key, this.doctorId});

  /// Preselected doctor (coming from Doctor details).
  final int? doctorId;

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  late _Step _step = widget.doctorId == null ? _Step.doctor : _Step.date;
  late final _Step _firstStep = _step;

  Doctor? _doctor;
  int _days = 14;
  AvailableDate? _date;
  Slot? _slot;

  /// "Sorry, this time was just taken…" shown on the time step.
  String? _conflict;
  String? _submitError;
  bool _submitting = false;

  // Bumping a key makes that step's AsyncLoader fetch again.
  int _datesKey = 0;
  int _slotsKey = 0;

  DoctorService get _doctors => context.read<DoctorService>();

  void _go(_Step step) => setState(() => _step = step);

  void _back() {
    if (_step.index > _firstStep.index) {
      _go(_Step.values[_step.index - 1]);
    } else {
      context.pop();
    }
  }

  Future<void> _confirm() async {
    final doctor = _doctor!, date = _date!, slot = _slot!;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final booked = await context.read<AppointmentService>().book(
        doctorId: doctor.id,
        date: date.date,
        startTime: slot.startTime,
      );
      if (!mounted) return;
      context.read<AppointmentsProvider>().changed();
      showSuccess(
        'Appointment booked for ${formatDate(booked.date)} at ${formatTime(booked.startTime)}.',
      );
      context.go(Routes.appointment(booked.id));
    } on ApiException catch (e) {
      if (!mounted) return;
      final slotProblem =
          e.type == ApiErrorType.validation &&
          (e.fieldErrors.containsKey('start_time') ||
              e.fieldErrors.containsKey('appointment_date'));
      setState(() {
        if (slotProblem) {
          // Slot no longer bookable: back to the time step with fresh slots.
          _conflict =
              e.fieldErrors['start_time'] ?? e.fieldErrors['appointment_date'];
          _slot = null;
          _slotsKey++;
          _step = _Step.time;
        } else {
          _submitError = e.fieldErrors['doctor_id'] ?? e.message;
        }
      });
    } catch (_) {
      // Not an API error (e.g. unexpected response): the booking may or may
      // not exist, so say so instead of pretending either way.
      if (mounted) {
        setState(
          () => _submitError = "We couldn't confirm your booking. Please check My appointments before trying again.",
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static const _titles = {
    _Step.doctor: 'Choose a doctor',
    _Step.date: 'Choose a date',
    _Step.time: 'Choose a time',
    _Step.review: 'Review and confirm',
  };

  @override
  Widget build(BuildContext context) {
    final total = _Step.values.length - _firstStep.index;
    final current = _step.index - _firstStep.index + 1;
    return PopScope(
      canPop: _step == _firstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Book appointment'),
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: _back,
          ),
        ),
        body: MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Step $current of $total',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      _titles[_step]!,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    LinearProgressIndicator(
                      value: current / total,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              ),
              if (_step != _Step.doctor && _doctor != null)
                _Summary(
                  doctor: _doctor!,
                  date: _date,
                  slot: _slot,
                  step: _step,
                ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: KeyedSubtree(key: ValueKey(_step), child: _body()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() => switch (_step) {
    _Step.doctor => _doctorStep(),
    _Step.date => _dateStep(),
    _Step.time => _timeStep(),
    _Step.review => _reviewStep(),
  };

  // ---------------- Step 1: doctor ----------------
  Widget _doctorStep() => AsyncLoader<List<Doctor>>(
    load: () async =>
        (await _doctors.list()).where((d) => d.workingDays.isNotEmpty).toList(),
    builder: (context, list, reload) => list.isEmpty
        ? const EmptyView(
            icon: Icons.person_search_outlined,
            title: 'No doctors available',
            message: 'No doctor is taking appointments right now. Please try again later.',
          )
        : RefreshableList(
            onRefresh: reload,
            children: [
              for (final d in list) ...[
                DoctorCard(
                  doctor: d,
                  onTap: () => setState(() {
                    _doctor = d;
                    _date = null;
                    _slot = null;
                    _datesKey++;
                    _step = _Step.date;
                  }),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
  );

  // ---------------- Step 2: date ----------------
  Widget _dateStep() => AsyncLoader<List<AvailableDate>>(
    key: ValueKey('dates-$_datesKey-$_days'),
    load: () async {
      // Coming from Doctor details: load the doctor first (also checks it is active).
      if (_doctor == null) {
        final d = await _doctors.detail(widget.doctorId!);
        if (mounted) setState(() => _doctor = d);
      }
      return _doctors.availableDates(
        widget.doctorId ?? _doctor!.id,
        days: _days,
      );
    },
    builder: (context, dates, reload) {
      if (dates.isEmpty) {
        return EmptyView(
          icon: Icons.event_busy_outlined,
          title: 'No free days',
          message: 'This doctor has no free times in the next $_days days.',
          action: _days < 60
              ? OutlinedButton(
                  onPressed: () => setState(() => _days = 60),
                  child: const Text('Look further ahead'),
                )
              : null,
        );
      }
      return RefreshableList(
        onRefresh: reload,
        children: [
          for (final d in dates) ...[
            Card(
              child: ListTile(
                selected: _date?.date == d.date,
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(
                  formatDateLong(d.date),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${d.freeSlots} free time${d.freeSlots == 1 ? '' : 's'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() {
                  _date = d;
                  _slot = null;
                  _conflict = null;
                  _slotsKey++;
                  _step = _Step.time;
                }),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_days < 60)
            TextButton(
              onPressed: () => setState(() => _days = 60),
              child: const Text('Show more dates'),
            ),
        ],
      );
    },
  );

  // ---------------- Step 3: time ----------------
  Widget _timeStep() => AsyncLoader<DayAvailability>(
    key: ValueKey('slots-$_slotsKey'),
    load: () => _doctors.availability(_doctor!.id, _date!.date),
    builder: (context, day, reload) {
      final free = day.freeSlots;
      return RefreshableList(
        onRefresh: reload,
        children: [
          if (_conflict != null) ...[
            ErrorBanner(_conflict!),
            const SizedBox(height: AppSpacing.md),
          ],
          if (free.isEmpty)
            EmptyView(
              icon: Icons.event_busy_outlined,
              title: 'No free times left',
              message: 'All times on ${formatDate(day.date)} are taken now.',
              action: OutlinedButton(
                onPressed: () => setState(() {
                  _datesKey++;
                  _step = _Step.date;
                }),
                child: const Text('Choose another date'),
              ),
            )
          else ...[
            Text(
              'Grey times are already taken.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final s in day.slots)
                  ChoiceChip(
                    label: Text(formatTime(s.startTime)),
                    selected: _slot?.startTime == s.startTime,
                    onSelected: s.available
                        ? (_) => setState(() {
                            _slot = s;
                            _conflict = null;
                            _submitError = null;
                            _step = _Step.review;
                          })
                        : null,
                    tooltip: s.available ? 'Free' : 'Taken',
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );

  // ---------------- Step 4: review ----------------
  Widget _reviewStep() {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DoctorAvatar(_doctor!.name),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _doctor!.name,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_doctor!.specialization != null)
                            Text(
                              _doctor!.specialization!,
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.xl),
                _ReviewRow(
                  icon: Icons.calendar_today_outlined,
                  text: formatDateLong(_date!.date),
                ),
                _ReviewRow(
                  icon: Icons.schedule,
                  text: formatTimeRange(_slot!.startTime, _slot!.endTime),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'You can cancel in the app up to 2 hours before the appointment.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_submitError != null) ...[
          ErrorBanner(_submitError!),
          const SizedBox(height: AppSpacing.md),
        ],
        PrimaryButton(
          label: 'Confirm booking',
          loading: _submitting,
          onPressed: _confirm,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: _submitting ? null : () => _go(_Step.time),
          child: const Text('Choose a different time'),
        ),
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    ),
  );
}

/// What has been chosen so far, under the step header.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.doctor,
    required this.date,
    required this.slot,
    required this.step,
  });
  final Doctor doctor;
  final AvailableDate? date;
  final Slot? slot;
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final parts = [
      doctor.name,
      if (date != null && step.index > _Step.date.index) formatDate(date!.date),
      if (slot != null && step == _Step.review) formatTime(slot!.startTime),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Text(
        parts.join(' · '),
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
