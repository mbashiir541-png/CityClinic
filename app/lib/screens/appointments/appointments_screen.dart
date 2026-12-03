import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/state_views.dart';
import '../../models/appointment.dart';
import '../../navigation/app_router.dart';
import '../../providers/appointments_provider.dart';
import '../../services/appointment_service.dart';

/// Screen 10: Upcoming / Past / Cancelled (D9). The API decides which
/// appointment belongs to which tab and only returns the patient's own.
class AppointmentsScreen extends StatelessWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('My appointments'),
            bottom: const TabBar(tabs: [Tab(text: 'Upcoming'), Tab(text: 'Past'), Tab(text: 'Cancelled')]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => context.push(Routes.book()),
            icon: const Icon(Icons.add),
            label: const Text('Book'),
          ),
          body: const TabBarView(children: [
            _AppointmentList(scope: AppointmentScope.upcoming),
            _AppointmentList(scope: AppointmentScope.past),
            _AppointmentList(scope: AppointmentScope.cancelled),
          ]),
        ),
      );
}

class _AppointmentList extends StatelessWidget {
  const _AppointmentList({required this.scope});
  final AppointmentScope scope;

  static const _empty = {
    AppointmentScope.upcoming: ('No upcoming appointments', 'Book an appointment and it will show up here.'),
    AppointmentScope.past: ('No past appointments', 'Completed and missed visits will show up here.'),
    AppointmentScope.cancelled: ('No cancelled appointments', null),
  };

  @override
  Widget build(BuildContext context) {
    final service = context.read<AppointmentService>();
    return AsyncLoader<List<Appointment>>(
      load: () => service.list(scope),
      refreshOn: context.read<AppointmentsProvider>(),
      builder: (context, list, reload) {
        if (list.isEmpty) {
          final (title, message) = _empty[scope]!;
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              const SizedBox(height: 80),
              EmptyView(icon: Icons.event_note_outlined, title: title, message: message),
            ]),
          );
        }
        return MaxWidth(
          child: RefreshableList(
            onRefresh: reload,
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 96),
            children: [
              for (final a in list) ...[
                AppointmentCard(appointment: a, onTap: () => context.push(Routes.appointment(a.id))),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
        );
      },
    );
  }
}
