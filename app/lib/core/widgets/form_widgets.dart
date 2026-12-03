import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../errors/api_exception.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Text field that shows the local validator error first and otherwise the
/// server's error for this field (ApiException.fieldErrors[name]).
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.serverError,
    this.validator,
    this.hint,
    this.helper,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.prefixIcon,
    this.maxLength,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.none,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final String? serverError;
  final FormFieldValidator<String>? validator;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final IconData? prefixIcon;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        enabled: enabled,
        validator: validator,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        maxLength: maxLength,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helper,
          helperMaxLines: 3,
          errorText: serverError,
          counterText: '',
          prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
        ),
      );
}

/// Password field with a show/hide toggle (BLUEPRINT.md screen 4).
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.serverError,
    this.validator,
    this.helper,
    this.textInputAction = TextInputAction.next,
    this.autofillHints = const [AutofillHints.password],
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? serverError;
  final FormFieldValidator<String>? validator;
  final String? helper;
  final TextInputAction textInputAction;
  final Iterable<String> autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _obscure,
        enableSuggestions: false,
        autocorrect: false,
        validator: widget.validator,
        textInputAction: widget.textInputAction,
        autofillHints: widget.autofillHints,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          errorText: widget.serverError,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
      );
}

/// Date picker field holding a `YYYY-MM-DD` string (empty = not set).
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.serverError,
    this.validator,
    this.firstDate,
    this.lastDate,
    this.helper,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? serverError;
  final FormFieldValidator<String>? validator;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? helper;

  @override
  Widget build(BuildContext context) => FormField<String>(
        initialValue: value,
        validator: (_) => validator?.call(value),
        builder: (state) => InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radius),
          onTap: () async {
            final now = DateTime.now();
            final last = lastDate ?? now;
            final initial = parseDate(value) ?? DateTime(now.year - 30, now.month, now.day);
            final picked = await showDatePicker(
              context: context,
              initialDate: initial.isAfter(last) ? last : initial,
              firstDate: firstDate ?? DateTime(1900),
              lastDate: last,
              initialEntryMode: DatePickerEntryMode.calendarOnly,
            );
            if (picked != null) {
              onChanged(toApiDate(picked));
              state.didChange(toApiDate(picked));
            }
          },
          child: InputDecorator(
            isEmpty: value == null || value!.isEmpty,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              errorText: state.errorText ?? serverError,
              prefixIcon: const Icon(Icons.cake_outlined),
              suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
            ),
            child: Text(value == null || value!.isEmpty ? '' : formatDate(value)),
          ),
        ),
      );
}

/// Full-width primary button that shows a spinner and blocks double taps.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: loading ? null : onPressed,
          child: loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(label),
        ),
      );
}

/// Red banner for errors that don't belong to one field.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.danger.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppSpacing.radius),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(message, style: const TextStyle(color: AppColors.danger))),
          ]),
        ),
      );
}

/// Narrow, centred, scrollable page body for forms (phones → tablets).
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
            child: AutofillGroup(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xl),
                children: children,
              ),
            ),
          ),
        ),
      );
}

/// Splits an [ApiException] into (banner message, field errors) for a form
/// whose fields are named [fields]. Field-level problems go under the field;
/// everything else goes in the banner.
({String? banner, Map<String, String> fields}) splitFormError(Object error, Set<String> fields) {
  if (error is! ApiException) return (banner: ApiException.serverMessage, fields: const {});
  final mine = Map.fromEntries(error.fieldErrors.entries.where((e) => fields.contains(e.key)));
  final unplaced = error.fieldErrors.entries.where((e) => !fields.contains(e.key)).map((e) => e.value);
  final showBanner = mine.isEmpty || unplaced.isNotEmpty;
  final banner = showBanner ? [if (mine.isEmpty) error.message, ...unplaced].join(' ') : null;
  return (banner: banner, fields: mine);
}
