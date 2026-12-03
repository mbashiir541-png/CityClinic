import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/feedback.dart';
import '../../providers/auth_provider.dart';

/// Screen 14: confirm, end the session on the server (best effort), clear the
/// stored token. The router then returns to Welcome.
Future<void> confirmAndLogout(BuildContext context) async {
  final auth = context.read<AuthProvider>();
  final ok = await confirmDialog(
    context,
    title: 'Log out?',
    message: 'You will need your phone number or email and password to log in again.',
    confirmLabel: 'Log out',
  );
  if (!ok) return;
  await auth.logout();
  showInfo('You have been logged out.');
}
