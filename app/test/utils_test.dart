import 'package:cityclinic_patient/core/utils/formatters.dart';
import 'package:cityclinic_patient/core/utils/validators.dart';
import 'package:cityclinic_patient/navigation/app_router.dart';
import 'package:cityclinic_patient/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('validators', () {
    test('phone (same normalisation as the API)', () {
      expect(normalizePhone(' 061 222-2222 '), '0612222222');
      expect(normalizePhone('+252 (61) 222 2222'), '+252612222222');
      expect(Validators.phone('061 222 2222'), isNull);
      expect(Validators.phone('12'), isNotNull);
      expect(Validators.phone('abc1234567'), isNotNull);
      expect(Validators.phone('', optional: true), isNull);
    });

    test('login accepts phone or email', () {
      expect(Validators.login('0611111111'), isNull);
      expect(Validators.login('a@b.com'), isNull);
      expect(Validators.login('a@b'), isNotNull);
      expect(Validators.login(''), isNotNull);
    });

    test('password and confirmation', () {
      expect(Validators.password('1234567'), isNotNull);
      expect(Validators.password('12345678'), isNull);
      expect(Validators.password('x' * 73), isNotNull);
      expect(Validators.confirmPassword('abc', 'abd'), isNotNull);
      expect(Validators.confirmPassword('abc', 'abc'), isNull);
    });

    test('reset code is 6 digits', () {
      expect(Validators.resetCode('123456'), isNull);
      expect(Validators.resetCode('12345'), isNotNull);
      expect(Validators.resetCode('12a456'), isNotNull);
    });
  });

  group('formatters (clinic-local, never shifted)', () {
    test('dates and times', () {
      expect(formatDate('2026-11-29'), 'Sun, 29 Nov 2026');
      expect(formatTime('09:30:00'), '09:30');
      expect(formatTimeRange('09:00:00', '09:30:00'), '09:00 – 09:30');
      expect(formatDateTime('2026-11-29 07:00:00'), 'Sun, 29 Nov 2026 at 07:00');
      expect(toApiDate(DateTime(2026, 1, 5)), '2026-01-05');
      expect(formatDate(null), '');
    });

    test('age', () {
      expect(ageFrom('2000-08-20', today: DateTime(2026, 8, 19)), 25);
      expect(ageFrom('2000-08-20', today: DateTime(2026, 8, 20)), 26);
    });
  });

  group('auth redirect guard', () {
    test('unknown session stays on splash', () {
      expect(authRedirect(AuthStatus.unknown, Routes.home), Routes.splash);
      expect(authRedirect(AuthStatus.unknown, Routes.splash), isNull);
    });

    test('logged out users only see auth screens', () {
      expect(authRedirect(AuthStatus.unauthenticated, Routes.home), Routes.welcome);
      expect(authRedirect(AuthStatus.unauthenticated, '/appointments/5'), Routes.welcome);
      expect(authRedirect(AuthStatus.unauthenticated, Routes.login), isNull);
      expect(authRedirect(AuthStatus.unauthenticated, Routes.splash), Routes.welcome);
      // A session the server ended goes to Log in, which explains why
      expect(authRedirect(AuthStatus.unauthenticated, Routes.home, sessionExpired: true), Routes.login);
    });

    test('logged in users skip auth screens', () {
      expect(authRedirect(AuthStatus.authenticated, Routes.login), Routes.home);
      expect(authRedirect(AuthStatus.authenticated, Routes.splash), Routes.home);
      expect(authRedirect(AuthStatus.authenticated, '/doctors/3'), isNull);
    });
  });
}
