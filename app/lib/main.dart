import 'package:flutter/material.dart';

import 'app.dart';
import 'core/network/api_client.dart';
import 'services/appearance_storage.dart';
import 'services/token_storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    CityClinicApp(
      api: ApiClient(),
      storage: SecureTokenStorage(),
      appearanceStorage: SecureAppearanceStorage(),
    ),
  );
}
