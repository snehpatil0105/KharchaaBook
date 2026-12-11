import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_brand_logo.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_feedback.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';

/// Screen 1: Splash Screen.
/// Dynamically verifies authentication session, token validity, and email
/// verification status via the backend without any fixed artificial delay.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final isError = auth.status == AuthStatus.error;

    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const KbBrandLogo(
                    size: 64,
                    centered: true,
                    showTagline: true,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (!isError) ...[
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Verifying your secure session...',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ] else ...[
                    KbAlertBanner(
                      message:
                          auth.errorMessage ??
                          'Could not verify session. Please check your connection.',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    KbPrimaryButton(
                      label: 'Retry Connection',
                      onPressed: () => ref
                          .read(authProvider.notifier)
                          .checkSessionOnStartup(),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    TextButton(
                      onPressed: () => ref.read(authProvider.notifier).logout(),
                      child: const Text('Go to Sign In'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
