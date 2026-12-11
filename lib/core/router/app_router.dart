import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';
import 'package:kharchaabook/features/dashboard/presentation/main_dashboard_shell.dart';
import 'package:kharchaabook/features/auth/presentation/screens/create_account_password_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/create_new_password_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/email_otp_verification_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/login_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/password_reset_otp_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/register_screen.dart';
import 'package:kharchaabook/features/auth/presentation/screens/splash_screen.dart';

class _RouterRefreshListenable extends ChangeNotifier {
  void trigger() => notifyListeners();
}

CustomTransitionPage<void> _subtleFadePage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 200),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final listenable = _RouterRefreshListenable();
  ref.listen<AuthState>(authProvider, (_, _) => listenable.trigger());
  ref.onDispose(listenable.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final location = state.matchedLocation;

      if (auth.status == AuthStatus.initializing ||
          auth.status == AuthStatus.error) {
        return location == '/splash' ? null : '/splash';
      }

      if (auth.isAuthenticated) {
        return location == '/home' ? null : '/home';
      }

      // Stage 3 strictly requires an active, backend-issued registration token.
      // Direct access, restart, or manipulation without verification is blocked.
      if (location == '/register/create-password' &&
          !auth.hasValidRegistrationSession) {
        return '/register';
      }

      // Stage 2 requires an active OTP challenge.
      if (location == '/register/verify-otp' && auth.otpChallenge == null) {
        return '/register';
      }

      // When a persisted Stage 2 OTP challenge exists on startup, resume Stage 2
      if (auth.status == AuthStatus.emailVerificationPending &&
          auth.otpChallenge != null &&
          location == '/splash') {
        return '/register/verify-otp';
      }

      // When Stage 2 succeeds, automatically route to Stage 3
      if (auth.status == AuthStatus.passwordCreationPending &&
          auth.hasValidRegistrationSession &&
          location == '/register/verify-otp') {
        return '/register/create-password';
      }

      // Protect authenticated landing route strictly
      if (location == '/home' || location == '/splash') {
        return '/login';
      }

      // Protect password-reset steps when no active challenge/token exists
      if (location == '/password-reset-otp' && auth.otpChallenge == null) {
        return '/forgot-password';
      }
      if (location == '/create-new-password' &&
          auth.passwordResetToken == null) {
        return '/forgot-password';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) =>
            _subtleFadePage(state: state, child: const SplashScreen()),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) =>
            _subtleFadePage(state: state, child: const LoginScreen()),
      ),
      // Stage 1: Personal Information (Full Name + Email -> Send OTP)
      GoRoute(
        path: '/register',
        pageBuilder: (context, state) =>
            _subtleFadePage(state: state, child: const RegisterScreen()),
      ),
      // Stage 2: Mandatory Email OTP Verification
      GoRoute(
        path: '/register/verify-otp',
        pageBuilder: (context, state) => _subtleFadePage(
          state: state,
          child: const EmailOtpVerificationScreen(),
        ),
      ),
      // Stage 3: Create Password (strictly gated by backend registrationToken)
      GoRoute(
        path: '/register/create-password',
        pageBuilder: (context, state) => _subtleFadePage(
          state: state,
          child: const CreateAccountPasswordScreen(),
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (context, state) =>
            _subtleFadePage(state: state, child: const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/password-reset-otp',
        pageBuilder: (context, state) => _subtleFadePage(
          state: state,
          child: const PasswordResetOtpScreen(),
        ),
      ),
      GoRoute(
        path: '/create-new-password',
        pageBuilder: (context, state) => _subtleFadePage(
          state: state,
          child: const CreateNewPasswordScreen(),
        ),
      ),
      GoRoute(
        path: '/home',
        pageBuilder: (context, state) =>
            _subtleFadePage(state: state, child: const MainDashboardShell()),
      ),
    ],
  );
});
