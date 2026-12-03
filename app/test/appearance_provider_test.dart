import 'package:cityclinic_patient/providers/appearance_provider.dart';
import 'package:cityclinic_patient/services/appearance_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saved appearance is restored when the provider is recreated', () async {
    final storage = MemoryAppearanceStorage();
    final first = AppearanceProvider(storage);
    await first.setThemeMode(ThemeMode.dark);
    first.dispose();

    final restored = AppearanceProvider(storage);
    await restored.load();
    expect(restored.themeMode, ThemeMode.dark);
    restored.dispose();
  });
}
