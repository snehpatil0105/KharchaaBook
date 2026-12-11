import 'package:flutter/material.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';

/// Dynamic 3-step registration progress indicator for the mandatory
/// Personal Information -> Email Verification -> Create Password workflow.
class KbRegistrationStepper extends StatelessWidget {
  const KbRegistrationStepper({super.key, required this.currentStep});

  /// 1 = Personal Information, 2 = Email Verification, 3 = Create Password
  final int currentStep;

  String get _stepLabel => switch (currentStep) {
    1 => 'Step 1 of 3 — Personal Information',
    2 => 'Step 2 of 3 — Email Verification',
    _ => 'Step 3 of 3 — Create Password',
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                _stepLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${((currentStep / 3) * 100).round()}%',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: List.generate(3, (index) {
            final stepNum = index + 1;
            final isCompleted = stepNum < currentStep;
            final isActive = stepNum == currentStep;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: index < 2 ? 6 : 0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 6,
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? AppColors.success
                        : (isActive ? AppColors.primary : AppColors.secondary),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
