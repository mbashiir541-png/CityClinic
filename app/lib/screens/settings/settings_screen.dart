import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../providers/appearance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_service.dart';
import 'logout.dart';

/// Screen 13: account info, change password, privacy, version, log out.
/// No notification settings: the backend has no notifications (D10).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final patient = context.watch<AuthProvider>().patient;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: MaxWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: [
            const SectionTitle('Account'),
            Card(
              child: Column(
                children: [
                  InfoRow(
                    icon: Icons.phone_outlined,
                    label: 'Login phone',
                    value: patient?.loginPhone ?? 'Not set',
                  ),
                  InfoRow(
                    icon: Icons.mail_outline,
                    label: 'Login email',
                    value: patient?.email ?? 'Not set',
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_reset_outlined),
                    title: const Text('Change password'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (_) => const _ChangePasswordSheet(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose your theme',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined),
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined),
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {
                          context.watch<AppearanceProvider>().themeMode,
                        },
                        onSelectionChanged: (selection) =>
                            _setTheme(context, selection.first),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Privacy'),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'City Clinic stores your name, gender, date of birth, contact details and appointments '
                  'to provide your care. Clinic staff (reception, doctors and administrators) can see this '
                  'information; other patients cannot. Your password is stored encrypted and is never visible '
                  'to staff. On this phone, your sign-in is kept in secure storage and removed when you log out.',
                ),
              ),
            ),
            const SectionTitle('About'),
            const Card(
              child: InfoRow(
                icon: Icons.info_outline,
                label: 'App version',
                value: AppConfig.appVersion,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
              ),
              onPressed: () => confirmAndLogout(context),
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setTheme(BuildContext context, ThemeMode mode) async {
    try {
      await context.read<AppearanceProvider>().setThemeMode(mode);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your appearance preference could not be saved.'),
        ),
      );
    }
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _banner;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _banner = null;
      _fieldErrors = const {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthService>().changePassword(
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
      showSuccess('Password changed. Other devices have been logged out.');
    } catch (e) {
      if (!mounted) return;
      final split = splitFormError(e, const {
        'current_password',
        'new_password',
      });
      setState(() {
        _banner = split.banner;
        _fieldErrors = split.fields;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      left: AppSpacing.lg,
      right: AppSpacing.lg,
      bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
    ),
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Change password',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            PasswordField(
              controller: _current,
              label: 'Current password',
              autofillHints: const [AutofillHints.password],
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Enter your current password.'
                  : null,
              serverError: _fieldErrors['current_password'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _new,
              label: 'New password',
              helper: 'At least 8 characters.',
              autofillHints: const [AutofillHints.newPassword],
              validator: Validators.password,
              serverError: _fieldErrors['new_password'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _confirm,
              label: 'Repeat new password',
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) => Validators.confirmPassword(v, _new.text),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Change password',
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    ),
  );
}
