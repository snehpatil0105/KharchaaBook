import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_brand_logo.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/add_transaction_modal.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/auto_sync_sheet.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/bento_insights_row.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/serene_mint_header.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/parental_alerts_sheet.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';
import 'package:kharchaabook/features/splits/presentation/widgets/split_bills_sheet.dart';

/// Hybrid Dashboard Home Tab:
/// Option A's serene mint botanical look + budget ring + category donut + 4 quick actions
/// combined with Option B's 7-day trend sparkline & Auto-Captured SMS/UPI counter.
class DashboardHomeTab extends ConsumerWidget {
  const DashboardHomeTab({super.key, required this.onNavigateTab});

  final ValueChanged<int> onNavigateTab;

  String _formatMonthLabel(String yyyyMm) {
    try {
      final parts = yyyyMm.split('-');
      final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month) {
        return 'This Month (${DateFormat('MMM').format(dt)})';
      }
      return DateFormat('MMM yyyy').format(dt);
    } catch (_) {
      return 'This Month';
    }
  }

  Future<void> _pickMonth(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final now = DateTime.now();
    final months = List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return DateFormat('yyyy-MM').format(dt);
    });

    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Select Month',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          ...months.map((m) {
            final isSelected = m == current;
            return ListTile(
              title: Text(
                _formatMonthLabel(m),
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              trailing: isSelected
                  ? const Icon(Icons.check_rounded, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.pop(ctx, m),
            );
          }),
        ],
      ),
    );

    if (selected != null && selected != current) {
      await ref.read(dashboardProvider.notifier).loadDashboard(month: selected);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final state = ref.watch(dashboardProvider);
    final notifier = ref.read(dashboardProvider.notifier);
    final unreadAlerts = ref
        .watch(parentalProvider)
        .overview
        .unreadAlertsCount;
    final splitSummary = ref.watch(splitProvider).summary;
    final summary = state.summary;

    final firstName = (user?.fullName.trim().isNotEmpty == true)
        ? user!.fullName.trim().split(' ').first
        : 'Friend';
    final monthLabel = _formatMonthLabel(state.selectedMonth);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        leading: IconButton(
          tooltip: 'Sync Payment Messages',
          icon: const Icon(Icons.sync_rounded, color: AppColors.textPrimary),
          onPressed: () => showAutoSyncControlSheet(context),
        ),
        centerTitle: true,
        title: const KbBrandLogo(size: 32),
        actions: [
          IconButton(
            tooltip: 'Budget & Family Alerts',
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.textPrimary,
                ),
                if (unreadAlerts > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        unreadAlerts > 9 ? '9+' : '$unreadAlerts',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  )
                else if (state.permissions.isAnyAutoSyncActive)
                  Positioned(
                    right: 1,
                    top: 1,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: () => showParentalAlertsSheet(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          if (state.permissions.smsGranted) {
            await notifier.syncSmsMessages(silentIfZero: true);
          } else {
            await notifier.loadDashboard();
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
          children: [
            // 1. Option A Serene Mint Botanical Header + Auto-Sync Pill
            SereneMintHeader(
              firstName: firstName,
              isAutoSyncActive: state.permissions.isAnyAutoSyncActive,
              isSyncing: state.isSyncingMessages,
              onSyncTap: () => showAutoSyncControlSheet(context),
            ),

            if (state.lastSyncBanner != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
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
                        state.lastSyncBanner!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: notifier.dismissSyncBanner,
                      child: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (state.errorMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.errorBorder),
                ),
                child: Text(
                  state.errorMessage!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.error,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 14),

            // 2. Option A Soft-Mint Hero Card with Circular Budget Ring
            HeroSpendCard(
              monthLabel: monthLabel,
              totalSpent: CurrencyFormatter.format(summary.totalSpent),
              totalIncome: CurrencyFormatter.formatCompact(summary.totalIncome),
              totalSaved: CurrencyFormatter.formatCompact(summary.totalSaved),
              monthlyBudget: CurrencyFormatter.formatCompact(
                summary.monthlyBudget,
              ),
              budgetUsedPercent: summary.budgetUsedPercent,
              onMonthTap: () => _pickMonth(context, ref, state.selectedMonth),
              onBudgetTap: () {
                if (summary.budgetLockedByParent) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Monthly budget is set by ${summary.budgetParentName ?? 'your Parent Admin'} and cannot be changed.',
                      ),
                    ),
                  );
                  return;
                }
                showEditBudgetDialog(context, ref, summary.monthlyBudget);
              },
            ),
            if (summary.budgetLockedByParent) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softAccent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.secondary.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Budget managed by ${summary.budgetParentName ?? 'Parent Admin'} (${CurrencyFormatter.format(summary.monthlyBudget)}/mo)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 3. Option B Bento Insights Row (7-Day Sparkline + Auto-Captured Counter)
            BentoInsightsRow(
              trend: summary.sevenDayTrend,
              avgDailySpend: summary.avgDailySpend,
              autoCapturedCount: summary.autoCapturedCount,
              isAutoSyncActive: state.permissions.isAnyAutoSyncActive,
              onAutoCaptureTap: () => showAutoSyncControlSheet(context),
            ),

            // Split Bills Live Status Banner (shown whenever splits are pending or matched!)
            if (splitSummary.awaitingConfirmationCount > 0 ||
                splitSummary.pendingParticipantsCount > 0) ...[
              const SizedBox(height: 12),
              Material(
                color: splitSummary.awaitingConfirmationCount > 0
                    ? AppColors.successSoft
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: InkWell(
                  onTap: () => showSplitBillsSheet(context, ref),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: splitSummary.awaitingConfirmationCount > 0
                            ? AppColors.successBorder
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor:
                              splitSummary.awaitingConfirmationCount > 0
                              ? AppColors.success.withValues(alpha: 0.14)
                              : AppColors.softAccent,
                          child: Icon(
                            splitSummary.awaitingConfirmationCount > 0
                                ? Icons.check_circle_outline_rounded
                                : Icons.call_split_rounded,
                            size: 18,
                            color: splitSummary.awaitingConfirmationCount > 0
                                ? AppColors.success
                                : AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                splitSummary.awaitingConfirmationCount > 0
                                    ? '${splitSummary.awaitingConfirmationCount} Split Payment Detected — Confirm ✓'
                                    : 'Split Bills • ${CurrencyFormatter.format(splitSummary.totalPendingAmount)} pending',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      splitSummary.awaitingConfirmationCount > 0
                                      ? AppColors.success
                                      : AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                splitSummary.overdueWeekCount > 0
                                    ? '${splitSummary.overdueWeekCount} pending 7+ days (check cash payment)'
                                    : '${splitSummary.pendingParticipantsCount} friend${splitSummary.pendingParticipantsCount == 1 ? '' : 's'} remaining • Tap to view',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 4. Option A Quick Action Grid (4 clean white tiles)
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.add_rounded,
                    label: 'Add\nExpense',
                    iconColor: AppColors.primary,
                    circleBg: AppColors.softAccent,
                    onTap: () => showAddTransactionModal(
                      context,
                      initialType: 'expense',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.call_split_rounded,
                    label: splitSummary.pendingParticipantsCount > 0
                        ? 'Split Bill\n(${splitSummary.pendingParticipantsCount})'
                        : 'Split\nBill',
                    iconColor: AppColors.success,
                    circleBg: AppColors.successSoft,
                    onTap: () => showSplitBillsSheet(context, ref),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.track_changes_rounded,
                    label: 'Set\nBudget',
                    iconColor: const Color(0xFFDB2777),
                    circleBg: const Color(0xFFFDF2F8),
                    onTap: () {
                      if (summary.budgetLockedByParent) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Monthly budget is managed by ${summary.budgetParentName ?? 'your Parent Admin'} and cannot be changed.',
                            ),
                          ),
                        );
                        return;
                      }
                      showEditBudgetDialog(
                        context,
                        ref,
                        summary.monthlyBudget,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.bar_chart_rounded,
                    label: 'View\nReports',
                    iconColor: const Color(0xFF4F46E5),
                    circleBg: const Color(0xFFEEF2FF),
                    onTap: () => onNavigateTab(2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 5. Option A Expense by Category Donut Card
            CategoryDonutCard(
              totalSpent: summary.totalSpent,
              monthLabel: monthLabel,
              breakdown: summary.categoryBreakdown,
            ),
            const SizedBox(height: 14),

            // 6. Recent Transactions Card (Auto SMS/UPI & Manual)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                border: Border.all(color: AppColors.border),
                boxShadow: AppShadows.card,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Recent Transactions',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => onNavigateTab(1),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('View All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (state.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.primary,
                        ),
                      ),
                    )
                  else if (summary.recentTransactions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          const Text(
                            'No transactions yet this month.',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Tap below to automatically import online payments from your bank & UPI messages.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => showAutoSyncControlSheet(context),
                            icon: const Icon(Icons.sms_outlined, size: 18),
                            label: const Text('Sync Payment Messages'),
                          ),
                        ],
                      ),
                    )
                  else
                    ...summary.recentTransactions.map(
                      (tx) => TransactionRowTile(
                        tx: tx,
                        onTap: () {
                          if (tx.isLockedByParent) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'This expense was saved by your Parent Admin and cannot be edited or deleted.',
                                ),
                              ),
                            );
                            return;
                          }
                          showAddTransactionModal(context, existing: tx);
                        },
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

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.circleBg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color circleBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: circleBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
