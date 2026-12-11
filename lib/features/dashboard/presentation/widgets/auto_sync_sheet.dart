import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';

Future<void> showAutoSyncControlSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const _AutoSyncControlSheet(),
  );
}

class _AutoSyncControlSheet extends ConsumerWidget {
  const _AutoSyncControlSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardProvider);
    final notifier = ref.read(dashboardProvider.notifier);
    final perms = state.permissions;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.softAccent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.sms_outlined,
                    color: AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auto-Track Online Payments',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Automatically adds UPI & Bank payments from messages',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 1. Bank & UPI SMS Inbox + Live Receiver
            _PermissionCard(
              icon: Icons.mark_chat_read_outlined,
              title: 'Bank & UPI SMS Auto-Capture',
              subtitle: perms.smsGranted
                  ? 'Active — reads debit/credit/refund SMS from Indian banks & UPI'
                  : 'Allow SMS access to automatically import all past & new bank/UPI payments',
              isActive: perms.smsGranted,
              actionLabel: perms.smsGranted
                  ? (state.isSyncingMessages
                        ? 'Scanning...'
                        : 'Scan & Sync Now')
                  : 'Allow SMS Sync',
              onAction: state.isSyncingMessages
                  ? null
                  : () async {
                      if (perms.smsGranted) {
                        final res = await notifier.syncSmsMessages();
                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                res.inserted > 0
                                    ? 'Added ${res.inserted} online payments from SMS!'
                                    : 'No new payment SMS found (${res.skipped} already synced).',
                              ),
                            ),
                          );
                        }
                      } else {
                        final granted = await notifier.enableSmsAutoSync();
                        if (context.mounted && granted) {
                          Navigator.pop(context);
                        }
                      }
                    },
            ),
            const SizedBox(height: 12),

            // 2. UPI App Notification Listener (GPay, PhonePe, Paytm, BHIM)
            _PermissionCard(
              icon: Icons.notifications_active_outlined,
              title: 'UPI App Notifications (GPay, PhonePe, Paytm)',
              subtitle: perms.notificationAccessGranted
                  ? 'Active — captures live GPay, PhonePe, Paytm & BHIM notifications'
                  : 'Optional: capture live UPI app alerts even when no bank SMS arrives',
              isActive: perms.notificationAccessGranted,
              actionLabel: perms.notificationAccessGranted
                  ? 'Manage Settings'
                  : 'Enable Access',
              onAction: () => notifier.openNotificationAccessSettings(),
            ),
            const SizedBox(height: 14),

            // Zero-OTP Privacy Shield Notice
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.successBorder),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    color: AppColors.success,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Zero-OTP Privacy Shield: OTPs, UPI PINs, CVVs, passwords, and personal chats are ignored immediately on-device and never stored.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isActive;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isActive ? AppColors.secondary : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.successSoft
                      : AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  isActive ? 'ON' : 'OFF',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isActive ? AppColors.success : AppColors.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: isActive
                ? OutlinedButton(onPressed: onAction, child: Text(actionLabel))
                : FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ),
        ],
      ),
    );
  }
}
