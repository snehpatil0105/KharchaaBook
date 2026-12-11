import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_otp_input.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_registration_stepper.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';

/// Registration Stage 2: Mandatory Email OTP Verification Screen.
///
/// Enforces a persistent 60-second resend countdown (backed by server timestamps
/// and FlutterSecureStorage) that survives minimizing, navigation, and restarts.
/// Unlocks Stage 3 (Create Password) strictly after backend OTP verification.
class EmailOtpVerificationScreen extends ConsumerStatefulWidget {
  const EmailOtpVerificationScreen({super.key});

  @override
  ConsumerState<EmailOtpVerificationScreen> createState() =>
      _EmailOtpVerificationScreenState();
}

class _EmailOtpVerificationScreenState
    extends ConsumerState<EmailOtpVerificationScreen>
    with WidgetsBindingObserver {
  final _otpKey = GlobalKey<KbOtpInputState>();
  String _otp = '';
  Timer? _ticker;
  int _resendRemaining = 0;
  int _expiryRemaining = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimers();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _syncTimers());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTimers();
    }
  }

  void _syncTimers() {
    final challenge = ref.read(authProvider).otpChallenge;
    if (challenge == null) return;
    final nextResend = challenge.remainingCooldownSeconds();
    final nextExpiry = challenge.remainingExpirySeconds();
    if (mounted &&
        (nextResend != _resendRemaining || nextExpiry != _expiryRemaining)) {
      setState(() {
        _resendRemaining = nextResend;
        _expiryRemaining = nextExpiry;
      });
    }
  }

  String _formatCountdown(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _verifyOtp() async {
    if (_otp.length != 6 || ref.read(authProvider).isBusy) return;
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(authProvider.notifier)
        .verifyRegistrationOtp(_otp);
    if (ok && mounted) {
      context.go('/register/create-password');
    }
  }

  Future<void> _resendOtp() async {
    if (_resendRemaining > 0 || ref.read(authProvider).isBusy) return;
    final ok = await ref
        .read(authProvider.notifier)
        .resendOtp(purpose: OtpPurpose.registration);
    if (ok && mounted) {
      _otpKey.currentState?.clear();
      setState(() => _otp = '');
      _syncTimers();
    }
  }

  Future<void> _changeEmail() async {
    if (ref.read(authProvider).isBusy) return;
    await ref.read(authProvider.notifier).changeRegistrationEmail();
    if (mounted) {
      context.go('/register');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final challenge = auth.otpChallenge;

    // Ensure timer immediately reflects newly reissued OTP challenges
    if (challenge != null) {
      final liveResend = challenge.remainingCooldownSeconds();
      final liveExpiry = challenge.remainingExpirySeconds();
      if (_resendRemaining == 0 && liveResend > 0) {
        _resendRemaining = liveResend;
      }
      if (_expiryRemaining == 0 && liveExpiry > 0) {
        _expiryRemaining = liveExpiry;
      }
    }

    return KbAuthScaffold(
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const KbRegistrationStepper(currentStep: 2),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.softAccent,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.secondary),
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                color: AppColors.primary,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Verify Your Email',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'We sent a 6-digit verification code from KharchaaBook to',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            challenge?.maskedEmail ?? 'your email address',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (auth.errorMessage != null) ...[
            KbAlertBanner(message: auth.errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ] else if (auth.infoMessage != null) ...[
            KbAlertBanner(message: auth.infoMessage!, type: KbAlertType.info),
            const SizedBox(height: AppSpacing.md),
          ],
          KbOtpInput(
            key: _otpKey,
            enabled: !auth.isBusy,
            onChanged: (val) => setState(() => _otp = val),
            onCompleted: (_) => _verifyOtp(),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _expiryRemaining > 0
                ? 'Code valid for ${_formatCountdown(_expiryRemaining)}'
                : 'Verification code expired. Please request a new OTP.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _expiryRemaining > 0
                  ? AppColors.textSecondary
                  : AppColors.error,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          KbPrimaryButton(
            label: 'Verify OTP',
            isLoading: auth.isBusy,
            onPressed: (_otp.length == 6 && !auth.isBusy) ? _verifyOtp : null,
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: TextButton(
              onPressed: (!auth.isBusy && _resendRemaining == 0)
                  ? _resendOtp
                  : null,
              child: Text(
                _resendRemaining > 0
                    ? 'Resend OTP in ${_formatCountdown(_resendRemaining)}'
                    : 'Resend OTP',
              ),
            ),
          ),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),
          TextButton.icon(
            onPressed: auth.isBusy ? null : _changeEmail,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Change Email Address'),
          ),
        ],
      ),
    );
  }
}
