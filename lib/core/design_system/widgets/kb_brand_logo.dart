import 'package:flutter/material.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';

/// Clean KharchaaBook brand mark and wordmark adapting to Light & Dark themes.
class KbBrandLogo extends StatelessWidget {
  const KbBrandLogo({
    super.key,
    this.size = 44,
    this.showTagline = false,
    this.centered = false,
  });

  final double size;
  final bool showTagline;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        Icons.account_balance_wallet_rounded,
        color: scheme.onPrimary,
        size: size * 0.52,
      ),
    );

    if (centered) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          const SizedBox(height: AppSpacing.sm),
          Text(
            'KharchaaBook',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (showTagline) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Smart Expense & Family Finance',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'KharchaaBook',
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showTagline)
                Text(
                  'Smart Expense & Family Finance',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
