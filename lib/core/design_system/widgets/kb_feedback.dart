import 'package:flutter/material.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/utils/validators.dart';

enum KbAlertType { error, success, info }

class KbAlertBanner extends StatelessWidget {
  const KbAlertBanner({
    super.key,
    required this.message,
    this.type = KbAlertType.error,
  });

  final String message;
  final KbAlertType type;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, border, fg, icon) = switch (type) {
      KbAlertType.error => (
        isDark ? AppColors.errorSoftDark : AppColors.errorSoft,
        isDark ? AppColors.errorBorderDark : AppColors.errorBorder,
        isDark ? AppColors.errorLight : AppColors.error,
        Icons.error_outline_rounded,
      ),
      KbAlertType.success => (
        isDark ? AppColors.successSoftDark : AppColors.successSoft,
        isDark ? AppColors.successBorderDark : AppColors.successBorder,
        AppColors.success,
        Icons.check_circle_outline_rounded,
      ),
      KbAlertType.info => (
        isDark ? AppColors.darkSoftAccent : AppColors.softAccent,
        isDark ? AppColors.darkSoftAccentBorder : AppColors.softAccentBorder,
        isDark ? AppColors.secondary : AppColors.primary,
        Icons.info_outline_rounded,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class KbPasswordStrengthMeter extends StatelessWidget {
  const KbPasswordStrengthMeter({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final evaluation = AuthValidators.evaluatePassword(password);
    final Color barColor = switch (evaluation.score) {
      <= 1 => scheme.error,
      2 => AppColors.warning,
      3 => AppColors.secondary,
      _ => AppColors.success,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: password.isEmpty ? 0 : evaluation.score / 4,
                  minHeight: 6,
                  backgroundColor: scheme.outline,
                  color: barColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              password.isEmpty ? 'Strength' : evaluation.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: password.isEmpty ? scheme.onSurfaceVariant : barColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _RuleChip(label: '8+ chars', met: evaluation.hasMinLength),
            _RuleChip(label: 'Uppercase', met: evaluation.hasUppercase),
            _RuleChip(label: 'Lowercase', met: evaluation.hasLowercase),
            _RuleChip(label: 'Number', met: evaluation.hasDigit),
            _RuleChip(label: 'Special', met: evaluation.hasSpecial),
          ],
        ),
      ],
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({required this.label, required this.met});
  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final color = met
        ? AppColors.success
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Consistent, responsive, keyboard-safe scaffold for Light & Dark auth screens.
class KbAuthScaffold extends StatelessWidget {
  const KbAuthScaffold({
    super.key,
    required this.child,
    this.appBarTitle,
    this.showBackButton = false,
  });

  final Widget child;
  final String? appBarTitle;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: (appBarTitle != null || showBackButton)
          ? AppBar(
              title: appBarTitle != null ? Text(appBarTitle!) : null,
              automaticallyImplyLeading: showBackButton,
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg - 4,
                vertical: AppSpacing.lg,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - AppSpacing.lg * 2).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSpacing.maxAuthCardWidth,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        border: Border.all(color: scheme.outline),
                        boxShadow: isDark ? null : AppShadows.card,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
