import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../navigation/app_router.dart';
import '../../services/auth_service.dart';

/// Screen 5: reset with a code issued at the clinic (D3). The clinic cannot
/// send email or SMS, so this screen says so honestly and never pretends a
/// message was sent.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _fields = {'login', 'code', 'new_password'};

  final _form = GlobalKey<FormState>();
  final _login = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _banner;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    for (final c in [_login, _code, _password, _confirm]) {
      c.dispose();
    }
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
      final message = await context.read<AuthService>().resetPassword(
        login: _login.text,
        code: _code.text,
        newPassword: _password.text,
      );
      if (!mounted) return;
      showSuccess(message);
      context.pushReplacement(Routes.login);
    } catch (e) {
      if (!mounted) return;
      final split = splitFormError(e, _fields);
      setState(() {
        // The code error is also the banner message; show it only once.
        _fieldErrors = split.fields;
        _banner = split.fields.isEmpty ? split.banner : null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const phone = AppConfig.clinicPhone;
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot password')),
      body: Form(
        key: _form,
        child: FormPage(
          children: [
            Text(
              '1. Get a reset code',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              phone.isEmpty
                  ? 'Visit or call City Clinic reception and ask for an app password reset code. '
                        'They will give you a 6-digit code that works for 30 minutes.'
                  : 'Visit City Clinic reception or call $phone and ask for an app password reset code. '
                        'They will give you a 6-digit code that works for 30 minutes.',
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'For your security, codes are never sent by email or SMS.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              '2. Set a new password',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppTextField(
              controller: _login,
              label: 'Phone number or email',
              prefixIcon: Icons.person_outline,
              keyboardType: TextInputType.emailAddress,
              validator: Validators.login,
              serverError: _fieldErrors['login'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _code,
              label: '6-digit code',
              prefixIcon: Icons.pin_outlined,
              keyboardType: TextInputType.number,
              maxLength: 6,
              validator: Validators.resetCode,
              serverError: _fieldErrors['code'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _password,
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
              validator: (v) => Validators.confirmPassword(v, _password.text),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Set new password',
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
