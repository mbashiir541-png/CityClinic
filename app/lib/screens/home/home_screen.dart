import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../models/appointment.dart';
import '../../navigation/app_router.dart';
import '../../providers/appointments_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/appointment_service.dart';

/// Screen 6: greeting, next upcoming appointment, Book button, quick links.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final patient = context.watch<AuthProvider>().patient;
    final appointments = context.read<AppointmentService>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: AsyncLoader<List<Appointment>>(
          load: () => appointments.list(AppointmentScope.upcoming),
          refreshOn: context.read<AppointmentsProvider>(),
          builder: (context, upcoming, reload) => MaxWidth(
            child: RefreshableList(
              onRefresh: reload,
              children: [
                const SizedBox(height: AppSpacing.md),
                Text(
                  '${greeting()},',
                  style: text.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  patient?.firstName ?? '',
                  style: text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (patient != null)
                  Text(
                    'Patient code ${patient.patientCode}',
                    style: text.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                SectionTitle(
                  'Next appointment',
                  trailing: upcoming.length > 1
                      ? TextButton(
                          onPressed: () => context.go(Routes.appointments),
                          child: Text('All (${upcoming.length})'),
                        )
                      : null,
                ),
                if (upcoming.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          Icon(
                            Icons.event_available_outlined,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            size: 32,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              "You don't have any upcoming appointments.",
                              style: text.bodyLarge?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  AppointmentCard(
                    appointment: upcoming.first,
                    highlight: true,
                    onTap: () =>
                        context.push(Routes.appointment(upcoming.first.id)),
                  ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: () => context.push(Routes.book()),
                  icon: const Icon(Icons.add),
                  label: const Text('Book appointment'),
                ),
                const SectionTitle('Quick links'),
                Row(
                  children: [
                    _QuickLink(
                      icon: Icons.medical_services_outlined,
                      label: 'Doctors',
                      onTap: () => context.go(Routes.doctors),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _QuickLink(
                      icon: Icons.calendar_month_outlined,
                      label: 'Appointments',
                      onTap: () => context.go(Routes.appointments),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _QuickLink(
                      icon: Icons.person_outline,
                      label: 'Profile',
                      onTap: () => context.go(Routes.profile),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.md,
            horizontal: AppSpacing.xs,
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
