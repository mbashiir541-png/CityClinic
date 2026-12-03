import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';

/// Screen 3: create a new patient record + app account (D1/D2).
/// Collects only what the API accepts; phone or email is required.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static const _fields = {
    'full_name',
    'phone',
    'email',
    'gender',
    'dob',
    'address',
    'password',
  };

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _gender;
  String? _dob;
  bool _busy = false;
  String? _banner;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _address, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _phoneOrEmail(String? _) {
    if (_phone.text.trim().isEmpty && _email.text.trim().isEmpty) {
      return 'Enter a phone number or an email address.';
    }
    return null;
  }

  Future<void> _submit() async {
    setState(() {
      _banner = null;
      _fieldErrors = const {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().register(
        fullName: _name.text.trim(),
        password: _password.text,
        phone: _phone.text,
        email: _email.text,
        gender: _gender,
        dob: _dob,
        address: _address.text,
      );
      showSuccess(
        'Welcome to City Clinic, ${_name.text.trim().split(' ').first}!',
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
      appBar: AppBar(title: const Text('Create account')),
      body: Form(
        key: _form,
        child: FormPage(
          children: [
            Text(
              'Fields marked * are required. You can log in with your phone number or email.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppTextField(
              controller: _name,
              label: 'Full name *',
              prefixIcon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              maxLength: 100,
              validator: (v) => Validators.required(v, 'Full name'),
              serverError: _fieldErrors['full_name'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _phone,
              label: 'Phone number',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              maxLength: 20,
              validator: (v) =>
                  Validators.phone(v, optional: true) ?? _phoneOrEmail(v),
              serverError: _fieldErrors['phone'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _email,
              label: 'Email',
              helper: 'Optional if you entered a phone number.',
              prefixIcon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              maxLength: 100,
              validator: (v) => Validators.email(v, optional: true),
              serverError: _fieldErrors['email'],
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String>(
              initialValue: _gender,
              decoration: InputDecoration(
                labelText: 'Gender',
                prefixIcon: const Icon(Icons.wc_outlined),
                errorText: _fieldErrors['gender'],
              ),
              items: const [
                DropdownMenuItem(value: 'Male', child: Text('Male')),
                DropdownMenuItem(value: 'Female', child: Text('Female')),
              ],
              onChanged: (v) => setState(() => _gender = v),
            ),
            const SizedBox(height: AppSpacing.md),
            DateField(
              label: 'Date of birth',
              value: _dob,
              onChanged: (v) => setState(() => _dob = v),
              serverError: _fieldErrors['dob'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _address,
              label: 'Address',
              prefixIcon: Icons.home_outlined,
              autofillHints: const [AutofillHints.fullStreetAddress],
              maxLength: 255,
              serverError: _fieldErrors['address'],
            ),
            const SizedBox(height: AppSpacing.md),
            PasswordField(
              controller: _password,
              label: 'Password *',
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
              label: 'Create account',
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: TextButton(
                onPressed: () => context.pushReplacement(Routes.claim),
                child: const Text(
                  'Already a patient at City Clinic? Connect your record',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
