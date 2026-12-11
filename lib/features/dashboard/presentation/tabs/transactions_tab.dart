import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/add_transaction_modal.dart';
import 'package:kharchaabook/features/dashboard/presentation/widgets/auto_sync_sheet.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';
import 'package:kharchaabook/features/splits/presentation/widgets/split_bills_sheet.dart';

class TransactionsTab extends ConsumerStatefulWidget {
  const TransactionsTab({super.key});

  @override
  ConsumerState<TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<TransactionsTab> {
  String _search = '';
  String _filter = 'all'; // all, auto, expense, income

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dashboardProvider);
    final splitSummary = ref.watch(splitProvider).summary;
    final filtered = state.allTransactions.where((tx) {
      if (_filter == 'auto' && !tx.isAutoCaptured) return false;
      if (_filter == 'expense' && tx.type != 'expense') return false;
      if (_filter == 'income' && !tx.isCredit) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final match =
            tx.merchant.toLowerCase().contains(q) ||
            tx.category.toLowerCase().contains(q) ||
            tx.paymentSource.toLowerCase().contains(q) ||
            (tx.note?.toLowerCase().contains(q) ?? false);
        if (!match) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          TextButton.icon(
            onPressed: () => showSplitBillsSheet(context, ref),
            icon: const Icon(Icons.call_split_rounded, size: 17),
            label: Text(
              splitSummary.pendingParticipantsCount > 0
                  ? 'Splits (${splitSummary.pendingParticipantsCount})'
                  : 'Splits',
            ),
          ),
          IconButton(
            tooltip: 'Sync SMS',
            onPressed: () => showAutoSyncControlSheet(context),
            icon: const Icon(Icons.sms_outlined, size: 20),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _search = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Search merchant, UPI app, category...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildChip('all', 'All (${state.allTransactions.length})'),
                const SizedBox(width: 8),
                _buildChip('auto', 'Auto SMS/UPI'),
                const SizedBox(width: 8),
                _buildChip('expense', 'Expenses'),
                const SizedBox(width: 8),
                _buildChip('income', 'Income & Refunds'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.softAccent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.secondary.withValues(alpha: 0.4),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Last 7 days shown item-by-item. Older expenses this month are saved as category totals.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: (filtered.isEmpty &&
                    state.summary.archivedCategoryTotals.isEmpty)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 48,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No matching transactions',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Sync your payment messages or tap + to add an expense.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    children: [
                      if (filtered.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            border: Border.all(color: AppColors.border),
                            boxShadow: AppShadows.card,
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < filtered.length; i++) ...[
                                TransactionRowTile(
                                  tx: filtered[i],
                                  onTap: () {
                                    if (filtered[i].isLockedByParent) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'This expense was saved by your Parent Admin and cannot be edited or deleted.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                    showAddTransactionModal(
                                      context,
                                      existing: filtered[i],
                                    );
                                  },
                                  onDelete: filtered[i].isLockedByParent
                                      ? null
                                      : () => ref
                                            .read(dashboardProvider.notifier)
                                            .deleteTransaction(filtered[i].id),
                                ),
                                if (i < filtered.length - 1) const Divider(),
                              ],
                            ],
                          ),
                        ),
                      if (state.summary.archivedCategoryTotals.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            border: Border.all(color: AppColors.border),
                            boxShadow: AppShadows.card,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.pie_chart_outline_rounded,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Earlier This Month (Category Totals)',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...state.summary.archivedCategoryTotals.map((a) {
                                final style = FinanceCategories.styleFor(
                                  a.category,
                                );
                                final isCredit = a.type != 'expense';
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: style.softBg,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Icon(
                                          style.icon,
                                          size: 17,
                                          color: style.color,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              a.category,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              '${a.transactionCount} transaction${a.transactionCount == 1 ? '' : 's'} (>7 days old)',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        CurrencyFormatter.formatSigned(
                                          a.amount,
                                          isCredit: isCredit,
                                        ),
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isCredit
                                              ? AppColors.success
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String key, String label) {
    final selected = _filter == key;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.secondary,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: selected ? AppColors.primaryHover : AppColors.textSecondary,
      ),
      onSelected: (_) => setState(() => _filter = key),
    );
  }
}
