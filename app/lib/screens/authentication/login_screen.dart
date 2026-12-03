import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/form_widgets.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';

/// Screen 4: phone-or-email + password (D1), show/hide password,
/// "Keep me signed in" (D7). The router moves to Home on success.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _login = TextEditingController();
  final _password = TextEditingController();
  bool _remember = true;
  bool _busy = false;
  String? _banner;
  String? _info;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    if (context.read<AuthProvider>().consumeSessionExpired()) {
      _info = 'Your session has ended. Please log in again.';
    }
  }

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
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
      await context.read<AuthProvider>().login(
        _login.text,
        _password.text,
        remember: _remember,
      );
      // Router redirect takes over (authenticated → Home).
    } catch (e) {
      if (!mounted) return;
      final split = splitFormError(e, const {'login', 'password'});
      setState(() {
        _banner = split.banner;
        _fieldErrors = split.fields;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log in')),
      body: Form(
        key: _form,
        child: FormPage(
          children: [
            Text(
              'Welcome back',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Log in with the phone number or email you registered with.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_info != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppSpacing.radius),
                ),
                child: Text(_info!),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppTextField(
              controller: _login,
              label: 'Phone number or email',
              prefixIcon: Icons.person_outline,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.telephoneNumber,
                AutofillHints.email,
              ],
              validator: Validators.login,
              serverError: _fieldErrors['login'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _password,
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Password is required.' : null,
              serverError: _fieldErrors['password'],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    value: _remember,
                    onChanged: (v) => setState(() => _remember = v ?? true),
                    title: const Text('Keep me signed in'),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.push(Routes.forgotPassword),
                child: const Text('Forgot password?'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(label: 'Log in', loading: _busy, onPressed: _submit),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: TextButton(
                onPressed: () => context.pushReplacement(Routes.register),
                child: const Text("New to City Clinic? Create an account"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
