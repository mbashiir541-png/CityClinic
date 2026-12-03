import 'package:flutter/foundation.dart';

/// Build-time configuration. Nothing secret lives here: the app only knows
/// where the API is.
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000/api/api.php
///   flutter run --dart-define=CLINIC_PHONE=+252612345678
class AppConfig {
  AppConfig._();

  static const _apiBaseUrlOverride = String.fromEnvironment('API_BASE_URL');

  /// Base URL of the PHP API (no trailing slash).
  ///
  /// Defaults: Android emulator reaches the PC via 10.0.2.2; desktop, web and
  /// the iOS simulator use localhost.
  static String get apiBaseUrl {
    final url = _apiBaseUrlOverride.isNotEmpty
        ? _apiBaseUrlOverride
        : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            ? 'http://10.0.2.2:8000/api/api.php'
            : 'http://localhost:8000/api/api.php';
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  /// Clinic phone number shown on the Forgot Password screen. Empty means
  /// "not configured": the screen then only tells the patient to contact the
  /// clinic, and never shows an invented number.
  static const clinicPhone = String.fromEnvironment('CLINIC_PHONE');

  /// Shown in Settings. Keep in step with `version:` in pubspec.yaml.
  static const appVersion = '1.0.0';

  /// Every API request gives up after this long (no infinite spinners).
  static const requestTimeout = Duration(seconds: 15);
}
