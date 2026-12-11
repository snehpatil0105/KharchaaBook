import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_otp_input.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';

/// Screen 6: Password Reset OTP Verification Screen.
class PasswordResetOtpScreen extends ConsumerStatefulWidget {
  const PasswordResetOtpScreen({super.key});

  @override
  ConsumerState<PasswordResetOtpScreen> createState() =>
      _PasswordResetOtpScreenState();
}

class _PasswordResetOtpScreenState
    extends ConsumerState<PasswordResetOtpScreen> {
  final _otpKey = GlobalKey<KbOtpInputState>();
  String _otp = '';
  Timer? _ticker;
  int _resendRemaining = 0;
  int _expiryRemaining = 0;

  @override
  void initState() {
    super.initState();
    _syncTimers();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _syncTimers());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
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

  String _formatSeconds(int total) {
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _verify() async {
    if (_otp.length != 6) return;
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(authProvider.notifier)
        .verifyPasswordResetOtp(_otp);
    if (ok && mounted) {
      context.push('/create-new-password');
    }
  }

  Future<void> _resend() async {
    final ok = await ref
        .read(authProvider.notifier)
        .resendOtp(purpose: OtpPurpose.passwordReset);
    if (ok) {
      _otpKey.currentState?.clear();
      _syncTimers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final challenge = auth.otpChallenge;

    return KbAuthScaffold(
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.darkSoftAccentBorder
                      : AppColors.softAccentBorder,
                ),
              ),
              child: Icon(
                Icons.shield_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Verify Reset Code',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'If an account exists for ${challenge?.maskedEmail ?? 'that email'}, enter the 6-digit password reset code below.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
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
            onCompleted: (_) => _verify(),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _expiryRemaining > 0
                ? 'Code expires in ${_formatSeconds(_expiryRemaining)}'
                : 'Code expired. Request a new code below.',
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
            label: 'Verify Code',
            isLoading: auth.isBusy,
            onPressed: _otp.length == 6 ? _verify : null,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                "Didn't receive a code?",
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton(
                onPressed: (!auth.isBusy && _resendRemaining == 0)
                    ? _resend
                    : null,
                child: Text(
                  _resendRemaining > 0
                      ? 'Resend in ${_formatSeconds(_resendRemaining)}'
                      : 'Resend Code',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
