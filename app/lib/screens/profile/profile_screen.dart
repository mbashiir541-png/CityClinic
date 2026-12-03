import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_widgets.dart';
import '../../models/patient.dart';
import '../../navigation/app_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/profile_service.dart';

/// Screen 12: staff-controlled fields are read-only; phone, email and address
/// are editable (D5). Only changed fields are sent.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.read<ProfileService>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: AsyncLoader<Patient>(
        load: () async {
          final p = await service.me();
          if (context.mounted) context.read<AuthProvider>().updatePatient(p);
          return p;
        },
        builder: (context, patient, reload) => MaxWidth(
          child: _ProfileForm(patient: patient, reload: reload),
        ),
      ),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.patient, required this.reload});
  final Patient patient;
  final Future<void> Function() reload;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: widget.patient.phone ?? '');
  late final _email = TextEditingController(text: widget.patient.email ?? '');
  late final _address = TextEditingController(
    text: widget.patient.address ?? '',
  );
  late Patient _saved = widget.patient;
  bool _busy = false;
  String? _banner;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Map<String, String> get _changes {
    final c = <String, String>{};
    if (_phone.text.trim() != (_saved.phone ?? ''))
      c['phone'] = _phone.text.trim();
    if (_email.text.trim() != (_saved.email ?? ''))
      c['email'] = _email.text.trim();
    if (_address.text.trim() != (_saved.address ?? ''))
      c['address'] = _address.text.trim();
    return c;
  }

  Future<void> _save() async {
    setState(() {
      _banner = null;
      _fieldErrors = const {};
    });
    if (!_form.currentState!.validate()) return;
    final changes = _changes;
    if (changes.isEmpty) return;
    setState(() => _busy = true);
    try {
      final updated = await context.read<ProfileService>().update(
        phone: changes['phone'],
        email: changes['email'],
        address: changes['address'],
      );
      if (!mounted) return;
      context.read<AuthProvider>().updatePatient(updated);
      setState(() {
        _saved = updated;
        _phone.text = updated.phone ?? '';
        _email.text = updated.email ?? '';
        _address.text = updated.address ?? '';
      });
      showSuccess('Your details were saved.');
    } catch (e) {
      if (!mounted) return;
      final split = splitFormError(e, const {'phone', 'email', 'address'});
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
    final p = _saved;
    final age = ageFrom(p.dob);
    final text = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: widget.reload,
      child: Form(
        key: _form,
        onChanged: () => setState(() {}), // enables Save when something changed
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: [
            Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: const Icon(
                  Icons.person,
                  size: 44,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              p.fullName,
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SectionTitle('Clinic record'),
            Card(
              child: Column(
                children: [
                  InfoRow(
                    icon: Icons.badge_outlined,
                    label: 'Patient code',
                    value: p.patientCode,
                  ),
                  InfoRow(
                    icon: Icons.wc_outlined,
                    label: 'Gender',
                    value: p.gender ?? 'Not recorded',
                  ),
                  InfoRow(
                    icon: Icons.cake_outlined,
                    label: 'Date of birth',
                    value: p.dob == null
                        ? 'Not recorded'
                        : '${formatDate(p.dob)}${age == null ? '' : ' ($age years)'}',
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'To correct your name, gender or date of birth, please ask the clinic reception.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SectionTitle('Contact details'),
            if (_banner != null) ...[
              ErrorBanner(_banner!),
              const SizedBox(height: AppSpacing.md),
            ],
            AppTextField(
              controller: _phone,
              label: 'Phone number',
              helper: 'Also used to log in.',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              validator: (v) => Validators.phone(v, optional: true),
              serverError: _fieldErrors['phone'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _email,
              label: 'Email',
              helper: 'Optional. Can also be used to log in.',
              prefixIcon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              maxLength: 100,
              validator: (v) {
                final err = Validators.email(v, optional: true);
                if (err != null) return err;
                if (_phone.text.trim().isEmpty && (v ?? '').trim().isEmpty) {
                  return 'Keep a phone number or an email to log in with.';
                }
                return null;
              },
              serverError: _fieldErrors['email'],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _address,
              label: 'Address',
              prefixIcon: Icons.home_outlined,
              maxLength: 255,
              textInputAction: TextInputAction.done,
              serverError: _fieldErrors['address'],
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Save changes',
              loading: _busy,
              onPressed: _changes.isEmpty ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
