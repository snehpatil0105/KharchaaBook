import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/parental/presentation/widgets/divide_budget_sheet.dart';

/// Rule 3: When Parent clicks a child's button in Parental Control, displays
/// ONLY category-wise expense data & divided sub-budgets (no raw transaction list),
/// plus Parent-only controls to Divide Budget, Save a Locked Expense, or Remove Child.
Future<void> showChildCategoryDataSheet(
  BuildContext context,
  String linkId,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ChildCategoryDataSheet(linkId: linkId),
  );
}

class _ChildCategoryDataSheet extends ConsumerWidget {
  const _ChildCategoryDataSheet({required this.linkId});

  final String linkId;

  Future<void> _showAddLockedExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    ChildNode child,
  ) async {
    final amountCtrl = TextEditingController();
    final merchantCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var category = FinanceCategories.expenseCategories.first.name;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Save Expense for ${child.childName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'This expense will appear on the child’s Dashboard and cannot be edited or deleted by the child.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                if (err != null) ...[
                  Text(
                    err!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Amount (₹)',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: merchantCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Expense Title / Payee',
                    hintText: 'e.g. School Fees, Bus Pass',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: FinanceCategories.expenseCategories
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c.name,
                          child: Row(
                            children: [
                              Icon(c.icon, size: 16, color: c.color),
                              const SizedBox(width: 8),
                              Text(c.name, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                final merchant = merchantCtrl.text.trim();
                if (amt <= 0 || merchant.isEmpty) {
                  setLocal(
                    () => err = 'Enter a valid amount and expense title.',
                  );
                  return;
                }
                final ok = await ref
                    .read(parentalProvider.notifier)
                    .addLockedExpenseForChild(
                      linkId: child.linkId,
                      amount: amt,
                      category: category,
                      merchant: merchant,
                      note: noteCtrl.text.trim(),
                    );
                if (ctx.mounted && ok) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Save Locked'),
            ),
          ],
        ),
      ),
    );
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
          'Only you (Parent Admin) can remove ${child.childName}. Removing stops budget locking and overspend alerts for this child.',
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
            child: const Text('Remove Child'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(parentalProvider.notifier).unlinkMember(child.linkId);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(parentalProvider).overview;
    ChildNode? child;
    for (final c in overview.children) {
      if (c.linkId == linkId) {
        child = c;
        break;
      }
    }
    if (child == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Member is no longer linked.'),
      );
    }

    final barColor = child.isOverallCrossed
        ? AppColors.error
        : (child.usedPercent >= 80 ? AppColors.warning : AppColors.primary);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.86,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Child Header
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppColors.softAccent,
                    child: Text(
                      child.childName.isNotEmpty
                          ? child.childName[0].toUpperCase()
                          : 'C',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          child.childName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${child.relationship} • ✓ OTP Verified • Category View',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove Child',
                    onPressed: () => _confirmRemoveChild(context, ref, child!),
                    icon: const Icon(
                      Icons.person_remove_outlined,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Overall Monthly Limit vs Expense
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: child.isOverallCrossed
                      ? AppColors.errorSoft
                      : AppColors.softAccent,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: child.isOverallCrossed
                        ? AppColors.errorBorder
                        : AppColors.secondary.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Monthly Limit',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          '${CurrencyFormatter.format(child.totalSpent)} / ${CurrencyFormatter.format(child.monthlyBudget)}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: child.isOverallCrossed
                                ? AppColors.error
                                : AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (child.usedPercent / 100).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: Colors.white,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      child.isOverallCrossed
                          ? 'Crossed limit by ${CurrencyFormatter.format(child.totalSpent - child.monthlyBudget)} • Alert & Gmail sent to Parent & Child'
                          : '${CurrencyFormatter.format(child.remainingBudget)} remaining (${child.usedPercent}% used)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: child.isOverallCrossed
                            ? AppColors.error
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Parent Action Buttons: Divide Budget + Save Locked Expense
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final target = child!;
                        Navigator.pop(context);
                        showDivideBudgetSheet(context, target);
                      },
                      icon: const Icon(Icons.pie_chart_outline_rounded, size: 17),
                      label: const Text('Edit Parts'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () =>
                          _showAddLockedExpenseDialog(context, ref, child!),
                      icon: const Icon(Icons.add_card_rounded, size: 17),
                      label: const Text('Save Expense'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size(0, 42),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Divided Sub-Budgets
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Divided Sub-Budgets',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${child.subBudgets.length} part${child.subBudgets.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (child.subBudgets.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text(
                    'No sub-budget parts configured yet. Tap "Edit Parts" to divide the monthly limit by category.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              else
                ...child.subBudgets.map((sub) {
                  final style = FinanceCategories.styleFor(sub.category);
                  final subColor = sub.isCrossed
                      ? AppColors.error
                      : style.color;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    sub.name,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  if (sub.isCrossed)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.errorSoft,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: AppColors.errorBorder,
                                        ),
                                      ),
                                      child: const Text(
                                        'Crossed',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.error,
                                        ),
                                      ),
                                    ),
                                ],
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
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (sub.usedPercent / 100).clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: AppColors.border,
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }),

              const Divider(height: 24),

              // Category-Wise Expense Breakdown ONLY (privacy-safe: no individual transactions!)
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Category-Wise Expenses',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.privacy_tip_outlined,
                    size: 15,
                    color: AppColors.textSecondary,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Category totals only',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (child.categoryBreakdown.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text(
                    'No category expenses recorded this month yet.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              else
                ...child.categoryBreakdown.map((cat) {
                  final style = FinanceCategories.styleFor(cat.category);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: style.softBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(style.icon, size: 18, color: style.color),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.category,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                '${cat.percentage}% of spend • ${cat.transactionCount} expense${cat.transactionCount == 1 ? '' : 's'}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(cat.amount),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
