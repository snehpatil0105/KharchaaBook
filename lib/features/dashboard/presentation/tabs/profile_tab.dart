import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/add_transaction_modal.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/auto_sync_sheet.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/child_category_data_sheet.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/divide_budget_sheet.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/link_child_otp_sheet.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/parental_alerts_sheet.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/topup_request_sheet.dart';

/// Option A — Serene Mint Family Hub styled Profile & Multi-Child Parental Control:
/// - Rule 1: Only Parent can remove a child; linked children cannot leave, turn off, or switch role.
/// - Rule 2: Parent-assigned budget & locked expenses show on Child Dashboard and cannot be edited by Child.
/// - Rule 3: Parental Control shows each child's Name, Budget, and Expense; tapping opens Category-Wise Data ONLY.
/// - Rule 4 & 5: Live pop-up notifications + official Gmail alerts to both Parent & Child on overspend.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  String _rolePillLabel(ParentalProfile profile, bool isLockedChild) {
    if (isLockedChild) return 'Child';
    if (!profile.enabled) return 'Personal';
    if (profile.role == 'parent') return 'Parent';
    if (profile.role == 'child') return 'Child';
    return 'Personal';
  }

  Future<void> _confirmRemoveChild(
    BuildContext context,
    WidgetRef ref,
    ChildNode child,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${child.childName}?'),
        content: Text(
          '${child.childName} will be removed from your Parental Control list and overspend alerts will stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(parentalProvider.notifier).unlinkMember(child.linkId);
    }
  }

  Future<void> _openDeleteAccountDialog(
    BuildContext context,
    WidgetRef ref, {
    required bool isLockedChild,
    String? parentName,
    required int childrenCount,
  }) async {
    if (isLockedChild) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Supervised Account'),
          content: Text(
            'Your account is currently under Parental Control managed by ${parentName ?? 'your Parent Admin'}. Ask your Parent Admin to release supervision before deleting your account.',
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(childrenCount: childrenCount),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final dash = ref.watch(dashboardProvider);
    final pState = ref.watch(parentalProvider);
    final pNotifier = ref.read(parentalProvider.notifier);
    final overview = pState.overview;
    final profile = overview.profile;
    final isLockedChild = overview.childSupervision != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => pNotifier.loadOverview(month: dash.selectedMonth),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
            children: [
              // 1. Serene Mint Profile Header (Option A style)
              if (user != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFE6FAF5), Color(0xFFC8F3E8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    border: Border.all(
                      color: AppColors.secondary.withValues(alpha: 0.35),
                    ),
                    boxShadow: AppShadows.card,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          user.fullName.isNotEmpty
                              ? user.fullName[0].toUpperCase()
                              : 'K',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    user.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 16,
                                  color: AppColors.success,
                                ),
                              ],
                            ),
                            Text(
                              user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Joined ${DateFormat('MMM yyyy').format(user.createdAt.toLocal())}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: (profile.enabled || isLockedChild)
                                  ? AppColors.primary
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _rolePillLabel(profile, isLockedChild),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: (profile.enabled || isLockedChild)
                                    ? Colors.white
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Material(
                            color: Colors.white.withValues(alpha: 0.92),
                            shape: const CircleBorder(),
                            child: IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Budget & Family Alerts',
                              onPressed: () =>
                                  showParentalAlertsSheet(context, ref),
                              icon: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Icon(
                                    Icons.notifications_outlined,
                                    size: 20,
                                    color: AppColors.primary,
                                  ),
                                  if (overview.unreadAlertsCount > 0)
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
                                          overview.unreadAlertsCount > 9
                                              ? '9+'
                                              : '${overview.unreadAlertsCount}',
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              if (pState.successMessage != null) ...[
                const SizedBox(height: 10),
                _StatusBanner(
                  message: pState.successMessage!,
                  isError: false,
                  onDismiss: pNotifier.clearMessages,
                ),
              ],
              if (pState.errorMessage != null) ...[
                const SizedBox(height: 10),
                _StatusBanner(
                  message: pState.errorMessage!,
                  isError: true,
                  onDismiss: pNotifier.clearMessages,
                ),
              ],

              const SizedBox(height: 12),

              // 2. Option A Parental Control Switch & Segmented Parent | Child Selector
              Container(
                padding: const EdgeInsets.all(15),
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
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Parental Control',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                isLockedChild
                                    ? 'Locked by ${overview.childSupervision!.parentName} (Parent Admin)'
                                    : 'Family budgets & overspend alerts',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isLockedChild
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                  fontWeight: isLockedChild
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isLockedChild)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.softAccent,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.secondary.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Active',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Switch(
                            activeThumbColor: AppColors.primary,
                            value: profile.enabled,
                            onChanged: pState.isBusy
                                ? null
                                : (v) async {
                                    if (!v && overview.children.isNotEmpty) {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text(
                                            'Turn Off Parental Control?',
                                          ),
                                          content: Text(
                                            'All ${overview.children.length} linked child${overview.children.length == 1 ? '' : 'ren'} will be released immediately and will be able to set their own monthly budgets again.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.error,
                                                minimumSize: Size.zero,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 10,
                                                    ),
                                              ),
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text(
                                                'Turn Off & Release',
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok != true) return;
                                    }
                                    await pNotifier.toggleParentalEnabled(v);
                                  },
                          ),
                      ],
                    ),
                    if (profile.enabled || isLockedChild) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _SegmentPill(
                                label: 'Parent',
                                selected: !isLockedChild && profile.role == 'parent',
                                locked: isLockedChild,
                                onTap: (pState.isBusy || isLockedChild)
                                    ? null
                                    : () => pNotifier.selectRole('parent'),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _SegmentPill(
                                label: 'Child',
                                selected: isLockedChild || profile.role == 'child',
                                locked: isLockedChild,
                                onTap: (pState.isBusy || isLockedChild)
                                    ? null
                                    : () => pNotifier.selectRole('child'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 3. Parent View (Multi-Child Cards: Name, Budget, Expense -> Click for Category-Wise Data!)
              if ((profile.enabled && profile.role == 'parent') && !isLockedChild) ...[
                _buildParentChildrenSection(context, ref, pState, pNotifier),
                const SizedBox(height: 12),
              ],

              // 4. Child View (Locked — No Leave button, shows assigned budget & divided sub-budgets)
              if (isLockedChild || (profile.enabled && profile.role == 'child')) ...[
                _buildChildSupervisionSection(
                  context,
                  user?.email ?? '',
                  pState,
                  pNotifier,
                ),
                const SizedBox(height: 12),
              ],

              // 5. Option A Clean Account & Auto-Sync Card
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(color: AppColors.border),
                  boxShadow: AppShadows.card,
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.softAccent,
                        child: Icon(
                          Icons.sms_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      title: const Text(
                        'Auto-Track Bank SMS',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        dash.permissions.isAnyAutoSyncActive
                            ? 'Active • ${dash.summary.autoCapturedCount} auto-captured'
                            : 'Tap to enable Bank SMS & UPI sync',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Text(
                        dash.permissions.isAnyAutoSyncActive
                            ? 'Active ›'
                            : 'Setup ›',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: dash.permissions.isAnyAutoSyncActive
                              ? AppColors.success
                              : AppColors.primary,
                        ),
                      ),
                      onTap: () => showAutoSyncControlSheet(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isLockedChild
                            ? AppColors.softAccent
                            : const Color(0xFFFDF2F8),
                        child: Icon(
                          isLockedChild
                              ? Icons.lock_outline_rounded
                              : Icons.track_changes_rounded,
                          color: isLockedChild
                              ? AppColors.primary
                              : const Color(0xFFDB2777),
                        ),
                      ),
                      title: const Text(
                        'Monthly Spending Budget',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        isLockedChild
                            ? '${CurrencyFormatter.format(dash.summary.monthlyBudget)} • Managed by ${overview.childSupervision!.parentName}'
                            : CurrencyFormatter.format(
                                dash.summary.monthlyBudget,
                              ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Icon(
                        isLockedChild
                            ? Icons.lock_rounded
                            : Icons.edit_outlined,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        if (isLockedChild ||
                            dash.summary.budgetLockedByParent) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Your monthly budget is set by your Parent Admin and cannot be changed.',
                              ),
                            ),
                          );
                          return;
                        }
                        showEditBudgetDialog(
                          context,
                          ref,
                          dash.summary.monthlyBudget,
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              KbSecondaryButton(
                label: 'Sign Out Securely',
                icon: Icons.logout_rounded,
                onPressed: auth.isBusy
                    ? null
                    : () => ref.read(authProvider.notifier).logout(),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.errorBorder),
                  backgroundColor: AppColors.errorSoft.withValues(alpha: 0.45),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.delete_forever_outlined, size: 20),
                label: const Text(
                  'Delete Account',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onPressed: auth.isBusy
                    ? null
                    : () => _openDeleteAccountDialog(
                        context,
                        ref,
                        isLockedChild: isLockedChild,
                        parentName: overview.childSupervision?.parentName,
                        childrenCount: overview.children.length,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParentChildrenSection(
    BuildContext context,
    WidgetRef ref,
    ParentalState pState,
    ParentalNotifier pNotifier,
  ) {
    final overview = pState.overview;
    final profile = overview.profile;
    final fam = overview.familySummary;
    final pendingTopUps = overview.topUpRequests
        .where((r) => r.isPending)
        .toList();

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Family Name + "+ Link Child" button (Option A style!)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.familyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      fam.totalMembers == 0
                          ? 'Link children or family members via OTP'
                          : '${fam.totalMembers} linked • ${CurrencyFormatter.formatCompact(fam.totalSpent)} / ${CurrencyFormatter.formatCompact(fam.totalAllocatedBudget)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => showLinkChildOtpSheet(context),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Link Child'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: AppColors.softAccent,
                  side: BorderSide(
                    color: AppColors.secondary.withValues(alpha: 0.6),
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          // Pending Sub-Budget Top-Up Requests from Children (1-Tap Approve / Decline!)
          if (pendingTopUps.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.softAccent,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Top-Up Requests (${pendingTopUps.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...pendingTopUps.map(
                    (req) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${req.childName} • ${req.targetLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '+${CurrencyFormatter.format(req.requestedAmount)}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '"${req.reason}"',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  onPressed: pState.isBusy
                                      ? null
                                      : () => pNotifier.decideTopUp(
                                          requestId: req.id,
                                          decision: 'approved',
                                        ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.success,
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: const Text('Approve ✓'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: pState.isBusy
                                      ? null
                                      : () => pNotifier.decideTopUp(
                                          requestId: req.id,
                                          decision: 'declined',
                                        ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(
                                      color: AppColors.errorBorder,
                                    ),
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: const Text('Decline'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Pending OTP Invites
          if (overview.pendingInvitesSent.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...overview.pendingInvitesSent.map(
              (inv) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${inv.otherPartyName} (${inv.relationship})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Pending OTP • ${inv.otherPartyEmailMasked}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => showLinkChildOtpSheet(
                        context,
                        resumeInvite: inv,
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Enter OTP'),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => pNotifier.cancelInvite(inv.inviteId),
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Multi-Child Clean Summary Cards (Rule 3: Display Name, Budget & Expense; click opens Category-Wise Data ONLY!)
          if (overview.children.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'No children linked yet. Tap "+ Link Child" to send a 6-digit OTP via KharchaaBook Gmail and start setting budgets.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            )
          else
            ...overview.children.map((child) {
              final barColor = child.hasAnyOverspend
                  ? AppColors.error
                  : (child.usedPercent >= 80
                        ? AppColors.warning
                        : AppColors.primary);
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: child.hasAnyOverspend
                      ? AppColors.errorSoft
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: child.hasAnyOverspend
                        ? AppColors.errorBorder
                        : AppColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Name + Verified + Remove (Parent-only)
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: AppColors.softAccent,
                          child: Text(
                            child.childName.isNotEmpty
                                ? child.childName[0].toUpperCase()
                                : 'C',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      child.childName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (child.hasAnyOverspend) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.error,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: const Text(
                                        'Crossed',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                '✓ OTP Verified • ${child.relationship}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remove Child',
                          onPressed: () =>
                              _confirmRemoveChild(context, ref, child),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Row 2: Budget & Expense Summary
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Budget',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                CurrencyFormatter.format(child.monthlyBudget),
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Expense',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                CurrencyFormatter.format(child.totalSpent),
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: child.isOverallCrossed
                                      ? AppColors.error
                                      : AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${child.usedPercent}%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: barColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (child.usedPercent / 100).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: Colors.white,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Row 3: Button to View Category-Wise Data + Edit Budget
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => showChildCategoryDataSheet(
                              context,
                              child.linkId,
                            ),
                            icon: const Icon(
                              Icons.donut_small_rounded,
                              size: 16,
                            ),
                            label: const Text('Category Data'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () =>
                              showDivideBudgetSheet(context, child),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Edit Parts'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),

          // Option A Bottom Alert Status Toggle Pills ("App Alert ON" | "Gmail Alert ON")
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _AlertTogglePill(
                  label: profile.inAppAlertsEnabled
                      ? 'App Alert ON'
                      : 'App Alert OFF',
                  active: profile.inAppAlertsEnabled,
                  onTap: pState.isBusy
                      ? null
                      : () => pNotifier.updateFamilyPreferences(
                          inAppAlertsEnabled: !profile.inAppAlertsEnabled,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _AlertTogglePill(
                  label: profile.emailAlertsEnabled
                      ? 'Gmail Alert ON'
                      : 'Gmail Alert OFF',
                  active: profile.emailAlertsEnabled,
                  onTap: pState.isBusy
                      ? null
                      : () => pNotifier.updateFamilyPreferences(
                          emailAlertsEnabled: !profile.emailAlertsEnabled,
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChildSupervisionSection(
    BuildContext context,
    String userEmail,
    ParentalState pState,
    ParentalNotifier pNotifier,
  ) {
    final overview = pState.overview;
    final sup = overview.childSupervision;

    if (sup == null) {
      return Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Waiting for Parent Link',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Share your email ($userEmail) with your Parent Admin. Once you share the 6-digit OTP sent from kharchaabook@gmail.com, your monthly budget & divided parts will appear here and on your Dashboard.',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    final barColor = sup.isOverallCrossed
        ? AppColors.error
        : (sup.usedPercent >= 80 ? AppColors.warning : AppColors.primary);

    return Container(
      padding: const EdgeInsets.all(15),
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
            children: [
              const CircleAvatar(
                backgroundColor: AppColors.softAccent,
                child: Icon(
                  Icons.verified_user_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Supervised by ${sup.parentName}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Text(
                      '✓ OTP Verified • Only Parent can modify or remove',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Assigned Monthly Limit',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '${CurrencyFormatter.format(sup.totalSpent)} / ${CurrencyFormatter.format(sup.monthlyBudget)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: sup.isOverallCrossed
                      ? AppColors.error
                      : AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (sup.usedPercent / 100).clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: AppColors.border,
              color: barColor,
            ),
          ),
          if (sup.subBudgets.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Divided Sub-Budgets',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            ...sup.subBudgets.map((sub) {
              final style = FinanceCategories.styleFor(sub.category);
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            sub.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${CurrencyFormatter.format(sub.spentAmount)}/${CurrencyFormatter.format(sub.limitAmount)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: sub.isCrossed
                                ? AppColors.error
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (sub.usedPercent / 100).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: AppColors.border,
                        color: sub.isCrossed ? AppColors.error : style.color,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => showTopUpRequestSheet(context, sup),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
              label: const Text('Request Sub-Budget Top-Up'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(0, 42),
              ),
            ),
          ),
          if (overview.topUpRequests.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'My Top-Up Requests',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            ...overview.topUpRequests.take(4).map((req) {
              final badgeColor = req.isApproved
                  ? AppColors.success
                  : (req.isPending
                        ? const Color(0xFFB45309)
                        : AppColors.error);
              final badgeBg = req.isApproved
                  ? AppColors.successSoft
                  : (req.isPending
                        ? const Color(0xFFFFFBEB)
                        : AppColors.errorSoft);
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${req.targetLabel} (+${CurrencyFormatter.format(req.requestedAmount)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            req.reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        req.isApproved
                            ? 'Approved ✓'
                            : (req.isPending ? 'Pending' : 'Declined'),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.label,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              if (locked && selected) ...[
                const SizedBox(width: 5),
                const Icon(
                  Icons.lock_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertTogglePill extends StatelessWidget {
  const _AlertTogglePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.softAccent : AppColors.background,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active
                  ? AppColors.secondary.withValues(alpha: 0.45)
                  : AppColors.border,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: active ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isError ? AppColors.errorSoft : AppColors.successSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isError ? AppColors.errorBorder : AppColors.successBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            size: 18,
            color: isError ? AppColors.error : AppColors.success,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isError ? AppColors.error : AppColors.success,
              ),
            ),
          ),
          GestureDetector(
            onTap: onDismiss,
            child: Icon(
              Icons.close_rounded,
              size: 16,
              color: isError ? AppColors.error : AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog({required this.childrenCount});

  final int childrenCount;

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final password = _passwordCtrl.text;
    if (password.isEmpty) {
      setState(() => _error = 'Please enter your current password to confirm.');
      return;
    }
    setState(() {
      _deleting = true;
      _error = null;
    });
    final err = await ref.read(authProvider.notifier).deleteAccount(password);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _deleting = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 24),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Delete Account?',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This permanently deletes your KharchaaBook account, transactions, monthly budgets, split bills, and notifications. This action cannot be undone.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
            if (widget.childrenCount > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Text(
                  'All ${widget.childrenCount} linked child account${widget.childrenCount == 1 ? '' : 's'} will be automatically released from Parental Control.',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscure,
              enabled: !_deleting,
              decoration: InputDecoration(
                labelText: 'Confirm Current Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                ),
              ),
              onSubmitted: (_) => _deleting ? null : _confirmDelete(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          onPressed: _deleting ? null : _confirmDelete,
          child: _deleting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Delete Permanently'),
        ),
      ],
    );
  }
}
