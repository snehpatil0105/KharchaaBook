import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_registration_stepper.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_text_field.dart';
import 'package:kharchaabook/core/utils/validators.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';

/// Registration Stage 3: Create Password & Finalize Account.
///
/// Strictly gated by a backend-issued, single-use, email-bound registration
/// token produced ONLY after Stage 2 Email OTP Verification succeeds.
class CreateAccountPasswordScreen extends ConsumerStatefulWidget {
  const CreateAccountPasswordScreen({super.key});

  @override
  ConsumerState<CreateAccountPasswordScreen> createState() =>
      _CreateAccountPasswordScreenState();
}

class _CreateAccountPasswordScreenState
    extends ConsumerState<CreateAccountPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _acceptedTerms = false;
  bool _acceptedPrivacy = false;
  String? _consentError;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    final formValid = _formKey.currentState!.validate();
    if (!_acceptedTerms || !_acceptedPrivacy) {
      setState(() {
        _consentError =
            'Please accept both the Terms & Conditions and Privacy Policy.';
      });
      return;
    }
    setState(() => _consentError = null);
    if (!formValid) return;

    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(authProvider.notifier)
        .completeRegistration(
          password: _passwordCtrl.text,
          acceptedTerms: _acceptedTerms,
          acceptedPrivacy: _acceptedPrivacy,
        );

    if (ok && mounted) {
      context.go('/login');
    }
  }

  void _showPolicySheet({required String title, required String body}) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(body, style: Theme.of(ctx).textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.lg),
              KbPrimaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final verified = auth.verifiedRegistration;

    return KbAuthScaffold(
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const KbRegistrationStepper(currentStep: 3),
            const SizedBox(height: AppSpacing.lg),
            // Green Email Verification Success Indicator + Read-Only Verified Email
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.successBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: AppColors.success,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Email Verified Successfully',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          verified?.verifiedEmail ?? '',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Create Password',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Set a strong password to protect your KharchaaBook account.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            if (auth.errorMessage != null) ...[
              KbAlertBanner(message: auth.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            if (_consentError != null) ...[
              KbAlertBanner(message: _consentError!),
              const SizedBox(height: AppSpacing.md),
            ],
            KbTextField(
              controller: _passwordCtrl,
              label: 'Create Password',
              hintText: 'Enter a strong password',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              validator: AuthValidators.validateStrongPassword,
              enabled: !auth.isBusy,
              onChanged: (_) => setState(() {}),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            KbPasswordStrengthMeter(password: _passwordCtrl.text),
            const SizedBox(height: AppSpacing.md),
            KbTextField(
              controller: _confirmCtrl,
              label: 'Confirm Password',
              hintText: 'Re-enter your password',
              prefixIcon: Icons.lock_reset_rounded,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              validator: (v) =>
                  AuthValidators.validateConfirmPassword(v, _passwordCtrl.text),
              enabled: !auth.isBusy,
              onFieldSubmitted: (_) => _createAccount(),
              suffixIcon: IconButton(
                tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _ConsentCheckbox(
              value: _acceptedTerms,
              enabled: !auth.isBusy,
              label: 'I accept the ',
              linkText: 'Terms & Conditions',
              onChanged: (v) => setState(() {
                _acceptedTerms = v ?? false;
                if (_acceptedTerms && _acceptedPrivacy) _consentError = null;
              }),
              onLinkTap: () => _showPolicySheet(
                title: 'Terms & Conditions',
                body:
                    'By creating a KharchaaBook account, you agree to provide accurate information, protect your credentials, and use KharchaaBook strictly for lawful personal or family financial management.',
              ),
            ),
            _ConsentCheckbox(
              value: _acceptedPrivacy,
              enabled: !auth.isBusy,
              label: 'I accept the ',
              linkText: 'Privacy Policy',
              onChanged: (v) => setState(() {
                _acceptedPrivacy = v ?? false;
                if (_acceptedTerms && _acceptedPrivacy) _consentError = null;
              }),
              onLinkTap: () => _showPolicySheet(
                title: 'Privacy Policy',
                body:
                    'KharchaaBook encrypts sessions, hashes passwords using salted scrypt, stores OTP verifiers only as keyed hashes, and sends verification emails strictly from kharchaabook@gmail.com.',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            KbPrimaryButton(
              label: 'Create Account',
              isLoading: auth.isBusy,
              onPressed: _createAccount,
            ),
          ],
        ),
      ),
    );
  }
}

class _ConsentCheckbox extends StatelessWidget {
  const _ConsentCheckbox({
    required this.value,
    required this.enabled,
    required this.label,
    required this.linkText,
    required this.onChanged,
    required this.onLinkTap,
  });

  final bool value;
  final bool enabled;
  final String label;
  final String linkText;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onLinkTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Checkbox(
          value: value,
          visualDensity: VisualDensity.compact,
          onChanged: enabled ? onChanged : null,
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              GestureDetector(
                onTap: onLinkTap,
                child: Text(
                  linkText,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
