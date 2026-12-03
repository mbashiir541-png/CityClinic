import 'package:flutter/material.dart';

import '../services/appearance_storage.dart';

class AppearanceProvider extends ChangeNotifier {
  AppearanceProvider(this._storage);

  final AppearanceStorage _storage;
  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;

  Future<void> load() async {
    final savedTheme = await _storage.readTheme();
    if (savedTheme == 'dark') {
      _themeMode = ThemeMode.dark;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode themeMode) async {
    if (themeMode != ThemeMode.light && themeMode != ThemeMode.dark) {
      throw ArgumentError.value(
        themeMode,
        'themeMode',
        'Only light and dark themes are supported.',
      );
    }
    if (_themeMode == themeMode) return;

    final previous = _themeMode;
    _themeMode = themeMode;
    notifyListeners();
    try {
      await _storage.writeTheme(themeMode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {
      _themeMode = previous;
      notifyListeners();
      rethrow;
    }
  }
}
