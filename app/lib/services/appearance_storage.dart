import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class AppearanceStorage {
  Future<String?> readTheme();
  Future<void> writeTheme(String theme);
}

class SecureAppearanceStorage implements AppearanceStorage {
  SecureAppearanceStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'cityclinic.appearance';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readTheme() => _storage.read(key: _key);

  @override
  Future<void> writeTheme(String theme) =>
      _storage.write(key: _key, value: theme);
}

class MemoryAppearanceStorage implements AppearanceStorage {
  String? _theme;

  @override
  Future<String?> readTheme() async => _theme;

  @override
  Future<void> writeTheme(String theme) async => _theme = theme;
}
