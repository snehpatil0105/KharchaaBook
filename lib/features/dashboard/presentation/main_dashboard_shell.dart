import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/dashboard/presentation/tabs/dashboard_home_tab.dart';
import 'package:kharchaabook/features/dashboard/presentation/tabs/profile_tab.dart';
import 'package:kharchaabook/features/dashboard/presentation/tabs/reports_tab.dart';
import 'package:kharchaabook/features/dashboard/presentation/tabs/transactions_tab.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/add_transaction_modal.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/parental_alerts_sheet.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';
import 'package:kharchaabook/features/splits/presentation/widgets/split_bills_sheet.dart';

/// Main authenticated shell featuring Option A & B's signature 5-slot bottom
/// navigation bar with centered elevated teal "+" FAB.
class MainDashboardShell extends ConsumerStatefulWidget {
  const MainDashboardShell({super.key});

  @override
  ConsumerState<MainDashboardShell> createState() => _MainDashboardShellState();
}

class _MainDashboardShellState extends ConsumerState<MainDashboardShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _popupOpen = false;
  Timer? _alertPollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref
          .read(nativePaymentMessageServiceProvider)
          .requestPostNotificationPermission();
    });
    _alertPollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted) {
        ref.read(parentalProvider.notifier).pollAlertsForPopup();
      }
    });
  }

  @override
  void dispose() {
    _alertPollTimer?.cancel();
    _alertPollTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(dashboardProvider.notifier).refreshPermissions();
      ref.read(parentalProvider.notifier).loadOverview();
      ref.read(parentalProvider.notifier).pollAlertsForPopup();
    }
  }

  Future<void> _showOverspendPopup(ParentalAlert alert) async {
    if (_popupOpen || !mounted) return;
    _popupOpen = true;
    final isSplitMatch =
        alert.alertType == 'split_match_detected' &&
        (alert.category?.isNotEmpty ?? false);
    final isSplitAlert =
        alert.alertType == 'split_match_detected' ||
        alert.alertType == 'split_reminder';
    final isTopUpAlert = alert.alertType == 'topup_requested';
    final accentColor = isSplitAlert || isTopUpAlert
        ? AppColors.primary
        : AppColors.error;
    final accentBg = isSplitAlert || isTopUpAlert
        ? AppColors.softAccent
        : AppColors.errorSoft;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        icon: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accentBg,
            shape: BoxShape.circle,
          ),
          child: Icon(
            isSplitAlert
                ? Icons.call_split_rounded
                : (isTopUpAlert
                      ? Icons.add_circle_outline_rounded
                      : Icons.warning_amber_rounded),
            color: accentColor,
            size: 28,
          ),
        ),
        title: Text(
          alert.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: accentColor,
          ),
        ),
        content: Text(
          alert.message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textPrimary,
            height: 1.4,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: isSplitMatch
            ? [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    ref
                        .read(splitProvider.notifier)
                        .dismissMatch(alert.category!);
                  },
                  child: const Text('No, Not Split'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    ref
                        .read(splitProvider.notifier)
                        .confirmSettlement(alert.category!);
                  },
                  child: const Text('Yes, Split Paid ✓'),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Dismiss'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (isSplitAlert) {
                      showSplitBillsSheet(context, ref);
                    } else if (isTopUpAlert) {
                      _selectTab(3); // Open Profile -> Parental Control
                    } else {
                      showParentalAlertsSheet(context, ref);
                    }
                  },
                  child: Text(
                    isSplitAlert
                        ? 'Open Split Bills'
                        : (isTopUpAlert ? 'Review Request' : 'View Alerts'),
                  ),
                ),
              ],
      ),
    );
    _popupOpen = false;
    await ref.read(parentalProvider.notifier).dismissPopupAlert();
  }

  void _selectTab(int idx) => setState(() => _selectedIndex = idx);

  @override
  Widget build(BuildContext context) {
    ref.listen<ParentalAlert?>(
      parentalProvider.select((s) => s.pendingPopupAlert),
      (prev, next) {
        if (next != null && next.id != prev?.id) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showOverspendPopup(next);
          });
        }
      },
    );
    final tabs = [
      DashboardHomeTab(onNavigateTab: _selectTab),
      const TransactionsTab(),
      const ReportsTab(),
      const ProfileTab(),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: IndexedStack(index: _selectedIndex, children: tabs),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: SizedBox(
        width: 58,
        height: 58,
        child: FloatingActionButton(
          elevation: 4,
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          tooltip: 'Add Expense or Income',
          onPressed: () => showAddTransactionModal(context),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: AppColors.surface,
        elevation: 10,
        surfaceTintColor: Colors.white,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        notchMargin: 8,
        shape: const CircularNotchedRectangle(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        height: 68,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _NavItem(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: 'Home',
              selected: _selectedIndex == 0,
              onTap: () => _selectTab(0),
            ),
            _NavItem(
              icon: Icons.receipt_long_outlined,
              activeIcon: Icons.receipt_long_rounded,
              label: 'Transactions',
              selected: _selectedIndex == 1,
              onTap: () => _selectTab(1),
            ),
            const SizedBox(width: 52), // Space for centered elevated "+" FAB
            _NavItem(
              icon: Icons.pie_chart_outline_rounded,
              activeIcon: Icons.pie_chart_rounded,
              label: 'Reports',
              selected: _selectedIndex == 2,
              onTap: () => _selectTab(2),
            ),
            _NavItem(
              icon: Icons.person_outline_rounded,
              activeIcon: Icons.person_rounded,
              label: 'Profile',
              selected: _selectedIndex == 3,
              onTap: () => _selectTab(3),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.softAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 22,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
