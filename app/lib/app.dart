import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/feedback.dart';
import 'navigation/app_router.dart';
import 'providers/appointments_provider.dart';
import 'providers/appearance_provider.dart';
import 'providers/auth_provider.dart';
import 'services/appointment_service.dart';
import 'services/appearance_storage.dart';
import 'services/auth_service.dart';
import 'services/doctor_service.dart';
import 'services/profile_service.dart';
import 'services/token_storage.dart';

/// Root widget. Takes the API client and token storage from outside so tests
/// can pass fakes.
class CityClinicApp extends StatefulWidget {
  const CityClinicApp({
    super.key,
    required this.api,
    required this.storage,
    this.appearanceStorage,
  });

  final ApiClient api;
  final TokenStorage storage;
  final AppearanceStorage? appearanceStorage;

  @override
  State<CityClinicApp> createState() => _CityClinicAppState();
}

class _CityClinicAppState extends State<CityClinicApp> {
  late final AuthService _authService = AuthService(widget.api);
  late final ProfileService _profileService = ProfileService(widget.api);
  late final DoctorService _doctorService = DoctorService(widget.api);
  late final AppointmentService _appointmentService = AppointmentService(
    widget.api,
  );
  late final AuthProvider _auth = AuthProvider(
    api: widget.api,
    authService: _authService,
    profileService: _profileService,
    storage: widget.storage,
  );
  final AppointmentsProvider _appointmentEvents = AppointmentsProvider();
  late final AppearanceProvider _appearance = AppearanceProvider(
    widget.appearanceStorage ?? MemoryAppearanceStorage(),
  );
  late final GoRouter _router = createRouter(_auth);

  @override
  void initState() {
    super.initState();
    _appearance.load().catchError((Object error, StackTrace stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'appearance preferences',
        ),
      );
    });
  }

  @override
  void dispose() {
    _router.dispose();
    _auth.dispose();
    _appointmentEvents.dispose();
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider.value(value: _authService),
      Provider.value(value: _profileService),
      Provider.value(value: _doctorService),
      Provider.value(value: _appointmentService),
      ChangeNotifierProvider.value(value: _auth),
      ChangeNotifierProvider.value(value: _appointmentEvents),
      ChangeNotifierProvider.value(value: _appearance),
    ],
    child: Consumer<AppearanceProvider>(
      builder: (context, appearance, _) => MaterialApp.router(
        title: 'City Clinic',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: appMessengerKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: appearance.themeMode,
        routerConfig: _router,
        // Respect the user's text size but keep layouts usable.
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: mq.textScaler.clamp(maxScaleFactor: 1.6),
            ),
            child: child!,
          );
        },
      ),
    ),
  );
}
