import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';

Future<void> showLinkChildOtpSheet(
  BuildContext context, {
  PendingInvite? resumeInvite,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _LinkChildOtpSheet(resumeInvite: resumeInvite),
  );
}

class _LinkChildOtpSheet extends ConsumerStatefulWidget {
  const _LinkChildOtpSheet({this.resumeInvite});

  final PendingInvite? resumeInvite;

  @override
  ConsumerState<_LinkChildOtpSheet> createState() => _LinkChildOtpSheetState();
}

class _LinkChildOtpSheetState extends ConsumerState<_LinkChildOtpSheet> {
  static const _relationships = [
    'Child',
    'Son',
    'Daughter',
    'Spouse',
    'Family Member',
  ];

  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  late String _relationship;
  String? _inviteId;
  String? _childName;
  String? _childEmailMasked;
  String? _localError;
  int _resendSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final resume = widget.resumeInvite;
    if (resume != null) {
      _inviteId = resume.inviteId;
      _childName = resume.otherPartyName;
      _childEmailMasked = resume.otherPartyEmailMasked;
      _emailCtrl.text = resume.otherPartyEmail;
      _relationship = _relationships.contains(resume.relationship)
          ? resume.relationship
          : 'Child';
      _startCooldown(resume.resendCooldownSeconds);
    } else {
      _relationship = 'Child';
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _resendSeconds = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _localError = 'Please enter a valid KharchaaBook email.');
      return;
    }
    setState(() => _localError = null);

    final result = await ref
        .read(parentalProvider.notifier)
        .requestChildOtp(childEmail: email, relationship: _relationship);

    if (!mounted) return;
    if (result == null) {
      setState(
        () => _localError =
            ref.read(parentalProvider).errorMessage ??
            'Could not send verification code.',
      );
      return;
    }

    setState(() {
      _inviteId = result.inviteId;
      _childName = result.childName;
      _childEmailMasked = result.childEmailMasked;
      _otpCtrl.clear();
    });
    _startCooldown(result.resendCooldownSeconds);
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _localError = 'Enter the complete 6-digit OTP code.');
      return;
    }
    setState(() => _localError = null);

    final ok = await ref
        .read(parentalProvider.notifier)
        .verifyChildOtp(inviteId: _inviteId!, otp: otp);

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _localError =
            ref.read(parentalProvider).errorMessage ??
            'Incorrect or expired OTP. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(parentalProvider).isBusy;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final inOtpStep = _inviteId != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.softAccent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    inOtpStep
                        ? Icons.mark_email_read_outlined
                        : Icons.group_add_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inOtpStep
                            ? 'Verify Child OTP Code'
                            : 'Link Child / Family Member',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        inOtpStep
                            ? 'Step 2 of 2 • Enter 6-digit code sent via Gmail'
                            : 'Step 1 of 2 • OTP consent email via KharchaaBook',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_localError != null) ...[
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.errorBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _localError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (!inOtpStep) ...[
              const Text(
                'Child / Member KharchaaBook Email',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'e.g. aarav@gmail.com',
                  prefixIcon: Icon(Icons.email_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Relationship Label',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _relationships.map((rel) {
                  final selected = _relationship == rel;
                  return ChoiceChip(
                    label: Text(rel),
                    selected: selected,
                    selectedColor: AppColors.softAccent,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    side: BorderSide(
                      color: selected ? AppColors.primary : AppColors.border,
                    ),
                    onSelected: (_) => setState(() => _relationship = rel),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softAccent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.secondary.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'A 6-digit OTP will be emailed from kharchaabook@gmail.com to the child. Once verified, you can set and divide their monthly budget.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              KbPrimaryButton(
                label: 'Send OTP to Child Email',
                icon: Icons.send_rounded,
                isLoading: isBusy,
                onPressed: isBusy ? null : _sendOtp,
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'OTP sent from KharchaaBook Gmail to $_childName ($_childEmailMasked). Ask them for the 6-digit code.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.success,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Enter 6-Digit Verification Code',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 12,
                  color: AppColors.primary,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '••••••',
                  hintStyle: TextStyle(letterSpacing: 12),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              KbPrimaryButton(
                label: 'Verify & Link Child Node',
                icon: Icons.verified_rounded,
                isLoading: isBusy,
                onPressed: (isBusy || _otpCtrl.text.trim().length != 6)
                    ? null
                    : _verifyOtp,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: isBusy
                        ? null
                        : () => setState(() {
                            _inviteId = null;
                            _localError = null;
                          }),
                    child: const Text('Change Email'),
                  ),
                  TextButton(
                    onPressed: (isBusy || _resendSeconds > 0) ? null : _sendOtp,
                    child: Text(
                      _resendSeconds > 0
                          ? 'Resend in ${_resendSeconds}s'
                          : 'Resend OTP',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
