import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_text_field.dart';
import 'package:kharchaabook/core/utils/validators.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';

/// Screen 5: Forgot Password Screen.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(authProvider.notifier)
        .requestPasswordReset(_emailCtrl.text.trim());
    if (ok && mounted) {
      context.push('/password-reset-otp');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return KbAuthScaffold(
      showBackButton: true,
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkSoftAccentBorder
                        : AppColors.softAccentBorder,
                  ),
                ),
                child: Icon(
                  Icons.lock_reset_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  size: 26,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Forgot Password?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Enter your registered email address and we will send a 6-digit password reset code.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (auth.errorMessage != null) ...[
              KbAlertBanner(message: auth.errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            KbTextField(
              controller: _emailCtrl,
              label: 'Email Address',
              hintText: 'you@example.com',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              validator: AuthValidators.validateEmail,
              enabled: !auth.isBusy,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.lg),
            KbPrimaryButton(
              label: 'Send Reset Code',
              isLoading: auth.isBusy,
              onPressed: _submit,
            ),
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: auth.isBusy ? null : () => context.go('/login'),
              child: const Text('Back to Sign In'),
            ),
          ],
        ),
      ),
    );
  }
}
