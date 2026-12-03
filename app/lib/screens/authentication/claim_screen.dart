import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../providers/auth_provider.dart';

/// Screen 3b: connect an existing clinic record (D2). Patient code, date of
/// birth and phone must match the record exactly; the API never says which
/// one was wrong.
class ClaimScreen extends StatefulWidget {
  const ClaimScreen({super.key});

  @override
  State<ClaimScreen> createState() => _ClaimScreenState();
}

class _ClaimScreenState extends State<ClaimScreen> {
  static const _fields = {'patient_code', 'dob', 'phone', 'password', 'email'};

  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _dob;
  bool _busy = false;
  String? _banner;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    for (final c in [_code, _phone, _email, _password, _confirm]) {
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
      final auth = context.read<AuthProvider>();
      await auth.claim(
        patientCode: _code.text.trim().toUpperCase(),
        dob: _dob!,
        phone: _phone.text,
        password: _password.text,
        email: _email.text,
      );
      showSuccess(
        'Your record is connected. Welcome, ${auth.patient?.firstName ?? ''}!',
      );
    } catch (e) {
      if (!mounted) return;
      final split = splitFormError(e, _fields);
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
      appBar: AppBar(title: const Text('Connect your record')),
      body: Form(
        key: _form,
        child: FormPage(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppSpacing.radius),
              ),
              child: const Text(
                'If you have visited City Clinic before, you already have a patient record. '
                'Enter your patient code (for example PAT001, on your appointment card or from reception), '
                'your date of birth and the phone number the clinic has on file.',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppTextField(
              controller: _code,
              label: 'Patient code *',
              hint: 'PAT001',
              prefixIcon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.characters,
              maxLength: 30,
              validator: (v) => Validators.required(v, 'Patient code'),
              serverError: _fieldErrors['patient_code'],
            ),
            const SizedBox(height: AppSpacing.md),
            DateField(
              label: 'Date of birth *',
              value: _dob,
              onChanged: (v) => setState(() => _dob = v),
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Date of birth is required.'
                  : null,
              serverError: _fieldErrors['dob'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _phone,
              label: 'Phone number on file *',
              helper: 'You will also log in with this number.',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              validator: Validators.phone,
              serverError: _fieldErrors['phone'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _email,
              label: 'Email (optional)',
              prefixIcon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              maxLength: 100,
              validator: (v) => Validators.email(v, optional: true),
              serverError: _fieldErrors['email'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _password,
              label: 'Choose a password *',
              helper: 'At least 8 characters.',
              autofillHints: const [AutofillHints.newPassword],
              validator: Validators.password,
              serverError: _fieldErrors['password'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _confirm,
              label: 'Repeat password *',
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) => Validators.confirmPassword(v, _password.text),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Connect my record',
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              "Details don't match? Your phone number may have changed. Ask reception to update it, then try again.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
