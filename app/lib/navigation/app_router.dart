import 'package:go_router/go_router.dart';

import '../providers/auth_provider.dart';
import '../screens/authentication/claim_screen.dart';
import '../screens/authentication/forgot_password_screen.dart';
import '../screens/authentication/login_screen.dart';
import '../screens/authentication/register_screen.dart';
import '../screens/authentication/welcome_screen.dart';
import '../screens/appointments/appointment_detail_screen.dart';
import '../screens/appointments/appointments_screen.dart';
import '../screens/appointments/book_appointment_screen.dart';
import '../screens/doctors/doctor_detail_screen.dart';
import '../screens/doctors/doctors_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/splash/splash_screen.dart';
import 'main_shell.dart';

/// Route paths in one place.
class Routes {
  Routes._();

  static const splash = '/splash';
  static const welcome = '/welcome';
  static const login = '/login';
  static const register = '/register';
  static const claim = '/claim';
  static const forgotPassword = '/forgot-password';

  static const home = '/home';
  static const doctors = '/doctors';
  static String doctor(int id) => '/doctors/$id';
  static const appointments = '/appointments';
  static String appointment(int id) => '/appointments/$id';
  static const profile = '/profile';
  static const settings = '/profile/settings';
  static String book({int? doctorId}) => doctorId == null ? '/book' : '/book?doctor=$doctorId';

  /// Screens only for logged-out users.
  static const authOnly = {welcome, login, register, claim, forgotPassword};
}

/// Decides where the user may be, given the session state.
/// Pure function so it can be unit-tested.
String? authRedirect(AuthStatus status, String location, {bool sessionExpired = false}) {
  if (status == AuthStatus.unknown) {
    return location == Routes.splash ? null : Routes.splash;
  }
  final onAuthScreen = Routes.authOnly.contains(location);
  if (status == AuthStatus.unauthenticated) {
    // An ended session goes to Log in (which explains why); otherwise Welcome.
    return onAuthScreen ? null : (sessionExpired ? Routes.login : Routes.welcome);
  }
  // Authenticated: keep away from splash and the auth screens.
  return (onAuthScreen || location == Routes.splash) ? Routes.home : null;
}

GoRouter createRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: auth,
    redirect: (context, state) =>
        authRedirect(auth.status, state.matchedLocation, sessionExpired: auth.sessionExpired),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),

      // ---- Logged out
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(path: Routes.claim, builder: (_, _) => const ClaimScreen()),
      GoRoute(path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordScreen()),

      // ---- Logged in: bottom navigation shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.doctors,
              builder: (_, _) => const DoctorsScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) => DoctorDetailScreen(doctorId: int.tryParse(state.pathParameters['id'] ?? '')),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.appointments,
              builder: (_, _) => const AppointmentsScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      AppointmentDetailScreen(appointmentId: int.tryParse(state.pathParameters['id'] ?? '')),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.profile,
              builder: (_, _) => const ProfileScreen(),
              routes: [GoRoute(path: 'settings', builder: (_, _) => const SettingsScreen())],
            ),
          ]),
        ],
      ),

      // Booking is a full-screen flow on top of the shell
      GoRoute(
        path: '/book',
        builder: (_, state) => BookAppointmentScreen(doctorId: int.tryParse(state.uri.queryParameters['doctor'] ?? '')),
      ),
    ],
  );
}
