/// Form validators. They only make forms friendlier; the API re-validates
/// everything and its field errors are shown too.
class Validators {
  Validators._();

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? required(String? v, [String label = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$label is required.' : null;

  static String? email(String? v, {bool optional = false}) {
    if (v == null || v.trim().isEmpty) return optional ? null : 'Email is required.';
    return _email.hasMatch(v.trim()) ? null : 'Enter a valid email address.';
  }

  /// Same rule as the server's normalize_phone(): spaces, dashes, dots and
  /// brackets are ignored; 7–15 digits, optional leading +.
  static String? phone(String? v, {bool optional = false}) {
    if (v == null || v.trim().isEmpty) return optional ? null : 'Phone number is required.';
    final n = normalizePhone(v);
    final digits = n.replaceAll('+', '');
    if (RegExp(r'[^0-9+\s\-().]').hasMatch(v.trim())) return 'Use digits only.';
    return (digits.length < 7 || digits.length > 15) ? 'Enter a valid phone number.' : null;
  }

  /// Phone or email, as typed on the login screen.
  static String? login(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your phone number or email.';
    return v.contains('@') ? email(v) : phone(v);
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required.';
    if (v.length < 8) return 'Use at least 8 characters.';
    if (v.length > 72) return 'Use at most 72 characters.';
    return null;
  }

  static String? confirmPassword(String? v, String original) {
    if (v == null || v.isEmpty) return 'Please repeat the password.';
    return v == original ? null : "Passwords don't match.";
  }

  static String? resetCode(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter the 6-digit code from the clinic.';
    return RegExp(r'^\d{6}$').hasMatch(v.trim()) ? null : 'The code has 6 digits.';
  }
}

/// Mirrors the API's normalize_phone(): keep digits and a leading +.
String normalizePhone(String v) {
  final t = v.trim();
  final digits = t.replaceAll(RegExp(r'\D'), '');
  return t.startsWith('+') ? '+$digits' : digits;
}
