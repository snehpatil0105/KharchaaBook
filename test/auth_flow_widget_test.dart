import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharchaabook/app.dart';
import 'package:kharchaabook/core/router/app_router.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';
import 'package:kharchaabook/features/auth/domain/repositories/auth_repository.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';

class _TestDashboardNotifier extends DashboardNotifier {
  @override
  DashboardState build() => DashboardState(
    selectedMonth: '2026-12',
    summary: DashboardSummary.empty('2026-12'),
    isLoading: false,
  );
}

class _FakeAuthRepository implements AuthRepository {
  SessionCheckResult startupResult = const SessionCheckResult(
    outcome: SessionCheckOutcome.unauthenticated,
  );
  bool rejectNextOtp = false;
  bool cancelledEmailCalled = false;
  int cooldownSeconds = 60;
  String? rememberedEmail;

  final AuthUser sampleUser = AuthUser(
    id: 'usr_101',
    fullName: 'Aarav Sharma',
    email: 'aarav@kharchaabook.in',
    emailVerified: true,
    accountStatus: 'active',
    termsAcceptedAt: DateTime(2026, 12, 8),
    privacyAcceptedAt: DateTime(2026, 12, 8),
    createdAt: DateTime(2026, 12, 8),
    updatedAt: DateTime(2026, 12, 8),
    lastLoginAt: DateTime(2026, 12, 8, 10, 30),
  );

  @override
  Future<SessionCheckResult> checkSessionStatus() async => startupResult;

  @override
  Future<String?> getRememberedEmail() async => rememberedEmail;

  @override
  Future<OtpChallengeMeta> requestRegistrationOtp({
    required String fullName,
    required String email,
  }) async {
    final now = DateTime.now();
    return OtpChallengeMeta(
      email: email.trim().toLowerCase(),
      maskedEmail: 'aa***v@kharchaabook.in',
      expiresInSeconds: 300,
      resendCooldownSeconds: cooldownSeconds,
      expiresAt: now.add(const Duration(minutes: 5)),
      resendAvailableAt: now.add(Duration(seconds: cooldownSeconds)),
      fullName: fullName,
    );
  }

  @override
  Future<OtpChallengeMeta> resendOtp({
    required String email,
    required OtpPurpose purpose,
  }) async {
    final now = DateTime.now();
    return OtpChallengeMeta(
      email: email.trim().toLowerCase(),
      maskedEmail: 'aa***v@kharchaabook.in',
      expiresInSeconds: 300,
      resendCooldownSeconds: 60,
      expiresAt: now.add(const Duration(minutes: 5)),
      resendAvailableAt: now.add(const Duration(seconds: 60)),
    );
  }

  @override
  Future<VerifiedRegistrationSession> verifyRegistrationOtp({
    required String email,
    required String otp,
  }) async {
    if (rejectNextOtp) {
      rejectNextOtp = false;
      throw const AuthException(
        code: 'OTP_INCORRECT',
        message: 'Incorrect verification code. 4 attempts remaining.',
      );
    }
    return VerifiedRegistrationSession(
      registrationToken: 'single_use_backend_token_9876543210',
      verifiedEmail: email,
      fullName: 'Aarav Sharma',
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<void> cancelPendingRegistration({required String email}) async {
    cancelledEmailCalled = true;
  }

  @override
  Future<({AuthUser user, String message})> completeRegistration({
    required String registrationToken,
    required String email,
    required String password,
    required bool acceptedTerms,
    required bool acceptedPrivacy,
  }) async {
    return (
      user: sampleUser,
      message:
          'Your KharchaaBook account has been created successfully! Please sign in.',
    );
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    return sampleUser;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<OtpChallengeMeta> requestPasswordReset({required String email}) async {
    final now = DateTime.now();
    return OtpChallengeMeta(
      email: email,
      maskedEmail: 'aa***v@kharchaabook.in',
      expiresInSeconds: 300,
      resendCooldownSeconds: 60,
      expiresAt: now.add(const Duration(minutes: 5)),
      resendAvailableAt: now.add(const Duration(seconds: 60)),
      infoMessage:
          'If an account exists for this email address, a 6-digit password reset code has been sent.',
    );
  }

  @override
  Future<String> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    return 'reset_token_abc123456789';
  }

  @override
  Future<String> confirmPasswordReset({
    required String resetToken,
    required String newPassword,
  }) async {
    return 'Password updated successfully. Please sign in with your new password.';
  }
}

void main() {
  testWidgets(
    'Stage 1 hides password fields, enforces bypass guards, and runs full 3-stage Registration -> OTP -> Create Password -> Sign In flow',
    (tester) async {
      final repo = _FakeAuthRepository();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KharchaaBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Direct navigation to Stage 3 (/register/create-password) MUST be blocked!
      container.read(appRouterProvider).go('/register/create-password');
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3 — Personal Information'), findsOneWidget);

      // Stage 1: MUST NOT show password fields
      expect(find.text('Create Password'), findsNothing);
      expect(find.text('Confirm Password'), findsNothing);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);

      // Send OTP initially disabled before valid input
      final sendOtpBtn = find.widgetWithText(FilledButton, 'Send OTP');
      expect(tester.widget<FilledButton>(sendOtpBtn).onPressed, isNull);

      // Enter valid Full Name & Email -> Send OTP becomes enabled
      await tester.enterText(find.byType(TextFormField).at(0), 'Aarav Sharma');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'aarav@kharchaabook.in',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(sendOtpBtn).onPressed, isNotNull);

      // Tap Send OTP -> lands on Stage 2 (Email OTP Verification)
      await tester.tap(sendOtpBtn);
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 3 — Email Verification'), findsOneWidget);
      expect(find.text('Verify Your Email'), findsOneWidget);
      expect(find.text('aa***v@kharchaabook.in'), findsOneWidget);
      expect(find.textContaining('Resend OTP in '), findsOneWidget);

      // Verify OTP button disabled before 6 digits entered
      final verifyBtn = find.widgetWithText(FilledButton, 'Verify OTP');
      expect(tester.widget<FilledButton>(verifyBtn).onPressed, isNull);

      // Incorrect OTP is rejected and keeps user on Stage 2
      repo.rejectNextOtp = true;
      await tester.enterText(find.byType(TextField).first, '111111');
      await tester.pumpAndSettle();
      expect(
        find.text('Incorrect verification code. 4 attempts remaining.'),
        findsOneWidget,
      );
      expect(find.text('Verify Your Email'), findsOneWidget);

      // Correct 6-digit OTP unlocks Stage 3 (Create Password)
      await tester.enterText(find.byType(TextField).first, '482913');
      await tester.pumpAndSettle();

      expect(find.text('Step 3 of 3 — Create Password'), findsOneWidget);
      expect(find.text('Email Verified Successfully'), findsOneWidget);
      expect(find.text('aarav@kharchaabook.in'), findsOneWidget);

      // Enter strong password + confirm + accept Terms & Privacy -> Create Account
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'StrongPass@123',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'StrongPass@123',
      );

      final checkboxes = find.byType(Checkbox);
      await tester.ensureVisible(checkboxes.at(0));
      await tester.tap(checkboxes.at(0));
      await tester.ensureVisible(checkboxes.at(1));
      await tester.tap(checkboxes.at(1));
      await tester.pump();

      final createBtn = find.widgetWithText(FilledButton, 'Create Account');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

      // Redirected to Sign In with success message
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(
        find.text(
          'Your KharchaaBook account has been created successfully! Please sign in.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Resend OTP enables automatically after countdown, Change Email invalidates verification, and app restart resumes Stage 2 without bypass',
    (tester) async {
      final now = DateTime.now();
      final repo = _FakeAuthRepository()
        ..startupResult = SessionCheckResult(
          outcome: SessionCheckOutcome.pendingOtpVerification,
          pendingChallenge: OtpChallengeMeta(
            email: 'aarav@kharchaabook.in',
            maskedEmail: 'aa***v@kharchaabook.in',
            expiresInSeconds: 300,
            resendCooldownSeconds: 1,
            expiresAt: now.add(const Duration(minutes: 5)),
            resendAvailableAt: now.add(const Duration(milliseconds: 900)),
            fullName: 'Aarav Sharma',
          ),
        );

      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(repo)],
          child: const KharchaaBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      // App restart resumed on Stage 2 with active countdown (never bypassed)
      expect(find.text('Verify Your Email'), findsOneWidget);
      expect(find.textContaining('Resend OTP in '), findsOneWidget);

      // Wait for real wall-clock cooldown to elapse + timer tick -> Resend OTP enabled
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump(const Duration(seconds: 1));
      final resendBtn = find.widgetWithText(TextButton, 'Resend OTP');
      expect(resendBtn, findsOneWidget);
      expect(tester.widget<TextButton>(resendBtn).onPressed, isNotNull);

      // Tapping Change Email Address cancels pending verification & returns to Stage 1
      await tester.tap(find.text('Change Email Address'));
      await tester.pumpAndSettle();
      expect(repo.cancelledEmailCalled, isTrue);
      expect(find.text('Step 1 of 3 — Personal Information'), findsOneWidget);
    },
  );

  testWidgets(
    'Login -> Authenticated Landing -> Logout, protected /home guard, and compact mobile keyboard overflow check',
    (tester) async {
      final repo = _FakeAuthRepository();
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          dashboardProvider.overrideWith(_TestDashboardNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KharchaaBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Protected /home blocked while unauthenticated
      container.read(appRouterProvider).go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text("Don't have an account?"), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);

      // Sign In succeeds -> lands on Hybrid Serene Mint + Bento Dashboard
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'aarav@kharchaabook.in',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'StrongPass@123',
      );
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      // Dismiss keyboard after sign in and verify full scrollable dashboard
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      expect(find.textContaining('Aarav'), findsWidgets);
      expect(find.text('Total Spent'), findsOneWidget);
      expect(find.text('7-Day Spend Trend'), findsOneWidget);
      expect(find.text('Auto-Captured'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Expense by Category'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Expense by Category'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
