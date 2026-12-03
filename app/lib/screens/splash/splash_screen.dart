import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/state_views.dart';
import '../../providers/auth_provider.dart';

/// Screen 1: logo + session check. The router moves on as soon as
/// [AuthProvider.status] is known; a network failure shows Retry instead of
/// logging the patient out (BLUEPRINT.md 5.5).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<AuthProvider>().restoreSession(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final error = auth.startupError;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: error != null
                ? ErrorView(
                    key: const ValueKey('error'),
                    error: error,
                    onRetry: auth.restoreSession,
                  )
                : Column(
                    key: ValueKey('loading'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClinicLogo(size: 88),
                      SizedBox(height: AppSpacing.md),
                      Text(
                        'City Clinic',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      SizedBox(height: AppSpacing.xl),
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The City Clinic mark: a white cross on a teal rounded square
/// (same as the web app's favicon).
class ClinicLogo extends StatelessWidget {
  const ClinicLogo({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'City Clinic logo',
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: Icon(Icons.add_rounded, color: Colors.white, size: size * 0.7),
    ),
  );
}
