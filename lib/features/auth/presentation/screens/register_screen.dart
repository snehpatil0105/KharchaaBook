import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_brand_logo.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_registration_stepper.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_text_field.dart';
import 'package:kharchaabook/core/utils/validators.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';

/// Registration Stage 1: Enter Personal Information ONLY.
///
/// Collects Full Name and Email Address, validates them, requests a real
/// backend-generated 6-digit OTP via official KharchaaBook email, and navigates
/// to Stage 2 (Email OTP Verification). Password fields are strictly hidden
/// until email verification succeeds.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _submitting = false;

  bool get _isInputValid =>
      AuthValidators.validateFullName(_nameCtrl.text) == null &&
      AuthValidators.validateEmail(_emailCtrl.text) == null;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (_submitting || !_isInputValid) return;
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);

    final ok = await ref
        .read(authProvider.notifier)
        .requestRegistrationOtp(
          fullName: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
        );

    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      context.push('/register/verify-otp');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isBusy = _submitting || auth.isBusy;

    return KbAuthScaffold(
      showBackButton: true,
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const KbBrandLogo(size: 38),
            const SizedBox(height: AppSpacing.md),
            const KbRegistrationStepper(currentStep: 1),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Create Your Account',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Enter your name and email address. We will send a 6-digit verification code from KharchaaBook before you create a password.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (auth.errorMessage != null) ...[
              KbAlertBanner(message: auth.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            KbTextField(
              controller: _nameCtrl,
              label: 'Full Name',
              hintText: 'Enter your full name',
              prefixIcon: Icons.person_outline_rounded,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: AuthValidators.validateFullName,
              enabled: !isBusy,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            KbTextField(
              controller: _emailCtrl,
              label: 'Email Address',
              hintText: 'you@example.com',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              validator: AuthValidators.validateEmail,
              enabled: !isBusy,
              onChanged: (_) => setState(() {}),
              onFieldSubmitted: (_) => _sendOtp(),
            ),
            const SizedBox(height: AppSpacing.lg),
            KbPrimaryButton(
              label: 'Send OTP',
              isLoading: isBusy,
              onPressed: (_isInputValid && !isBusy) ? _sendOtp : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Already have an account?',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                TextButton(
                  onPressed: isBusy
                      ? null
                      : () {
                          ref.read(authProvider.notifier).clearMessages();
                          context.go('/login');
                        },
                  child: const Text('Sign In'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
