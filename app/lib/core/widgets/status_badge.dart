import 'package:flutter/material.dart';

import '../../models/appointment.dart';
import '../theme/app_theme.dart';

/// Appointment status pill. Always shows the text too, so colour is never
/// the only signal (BLUEPRINT.md 5.7).
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.statusText, {super.key});
  final String statusText;

  @override
  Widget build(BuildContext context) {
    final color = switch (parseStatus(statusText)) {
      AppointmentStatus.scheduled => AppColors.scheduled,
      AppointmentStatus.completed => AppColors.completed,
      AppointmentStatus.cancelled => AppColors.cancelled,
      AppointmentStatus.noShow => AppColors.noShow,
      AppointmentStatus.unknown => Theme.of(
        context,
      ).colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        statusText,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
