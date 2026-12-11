import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';

Future<void> showDivideBudgetSheet(BuildContext context, ChildNode child) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _DivideBudgetSheet(child: child),
  );
}

class _EditableSplitRow {
  _EditableSplitRow({
    required String name,
    required this.category,
    required double limit,
  }) : nameCtrl = TextEditingController(text: name),
       limitCtrl = TextEditingController(
         text: limit > 0 ? limit.toStringAsFixed(0) : '',
       );

  final TextEditingController nameCtrl;
  String category;
  final TextEditingController limitCtrl;

  double get limitValue => double.tryParse(limitCtrl.text.trim()) ?? 0;

  void dispose() {
    nameCtrl.dispose();
    limitCtrl.dispose();
  }
}

class _DivideBudgetSheet extends ConsumerStatefulWidget {
  const _DivideBudgetSheet({required this.child});

  final ChildNode child;

  @override
  ConsumerState<_DivideBudgetSheet> createState() => _DivideBudgetSheetState();
}

class _DivideBudgetSheetState extends ConsumerState<_DivideBudgetSheet> {
  late final TextEditingController _totalCtrl;
  late bool _alertInApp;
  late bool _alertEmail;
  final List<_EditableSplitRow> _rows = [];
  String? _localError;

  @override
  void initState() {
    super.initState();
    _totalCtrl = TextEditingController(
      text: widget.child.monthlyBudget.toStringAsFixed(0),
    );
    _alertInApp = widget.child.alertInApp;
    _alertEmail = widget.child.alertEmail;
    for (final s in widget.child.subBudgets) {
      _rows.add(
        _EditableSplitRow(
          name: s.name,
          category: s.category,
          limit: s.limitAmount,
        ),
      );
    }
  }

  @override
  void dispose() {
    _totalCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  double get _totalBudget => double.tryParse(_totalCtrl.text.trim()) ?? 0;

  double get _allocatedSum =>
      _rows.fold<double>(0, (sum, r) => sum + r.limitValue);

  void _applySmartSplit() {
    final total = _totalBudget > 0 ? _totalBudget : 5000.0;
    if (_totalBudget <= 0) {
      _totalCtrl.text = total.toStringAsFixed(0);
    }
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    final food = (total * 0.35).roundToDouble();
    final edu = (total * 0.25).roundToDouble();
    final transport = (total * 0.20).roundToDouble();
    final shopping = (total - food - edu - transport).clamp(100.0, total);

    _rows.addAll([
      _EditableSplitRow(
        name: 'Food & Canteen',
        category: 'Food & Dining',
        limit: food,
      ),
      _EditableSplitRow(
        name: 'Books & Study',
        category: 'Education',
        limit: edu,
      ),
      _EditableSplitRow(
        name: 'Daily Travel',
        category: 'Transport',
        limit: transport,
      ),
      _EditableSplitRow(
        name: 'Shopping & Fun',
        category: 'Shopping',
        limit: shopping,
      ),
    ]);
    setState(() => _localError = null);
  }

  void _addEmptyPart() {
    final usedCategories = _rows.map((e) => e.category).toSet();
    final nextCat = FinanceCategories.expenseCategories
        .firstWhere(
          (c) => !usedCategories.contains(c.name),
          orElse: () => FinanceCategories.expenseCategories.last,
        )
        .name;
    final remaining = (_totalBudget - _allocatedSum).clamp(0.0, _totalBudget);
    _rows.add(
      _EditableSplitRow(
        name: nextCat,
        category: nextCat,
        limit: remaining > 0 ? remaining : 500,
      ),
    );
    setState(() => _localError = null);
  }

  Future<void> _save() async {
    final total = _totalBudget;
    if (total <= 0) {
      setState(() => _localError = 'Enter a valid monthly budget above ₹0.');
      return;
    }

    final drafts = <SubBudgetDraft>[];
    for (final row in _rows) {
      final name = row.nameCtrl.text.trim();
      final limit = row.limitValue;
      if (name.isEmpty || limit <= 0) {
        setState(
          () => _localError =
              'Each budget part needs a name and an amount greater than ₹0.',
        );
        return;
      }
      drafts.add(
        SubBudgetDraft(
          name: name,
          category: row.category,
          limitAmount: limit,
        ),
      );
    }

    if (_allocatedSum > total + 0.01) {
      setState(
        () => _localError =
            'Divided parts (${CurrencyFormatter.format(_allocatedSum)}) exceed the total monthly limit (${CurrencyFormatter.format(total)}).',
      );
      return;
    }

    setState(() => _localError = null);

    final ok = await ref
        .read(parentalProvider.notifier)
        .saveChildBudgetAndSplits(
          linkId: widget.child.linkId,
          monthlyBudget: total,
          alertInApp: _alertInApp,
          alertEmail: _alertEmail,
          subBudgets: drafts,
        );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _localError =
            ref.read(parentalProvider).errorMessage ??
            'Could not save budget settings.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(parentalProvider).isBusy;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final total = _totalBudget;
    final allocated = _allocatedSum;
    final overAllocated = total > 0 && allocated > total + 0.01;
    final unallocated = (total - allocated).clamp(0.0, double.infinity);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 4, 18, bottomInset + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.child.childName}’s Budget',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Text(
                          'Set total monthly limit & divide into trackable parts',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_localError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorSoft,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.errorBorder),
                  ),
                  child: Text(
                    _localError!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Overall Monthly Budget Input
              const Text(
                'Overall Monthly Limit (₹)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _totalCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  prefixText: '₹ ',
                  hintText: '8000',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Live Allocation Summary Pill
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: overAllocated
                      ? AppColors.errorSoft
                      : AppColors.softAccent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: overAllocated
                        ? AppColors.errorBorder
                        : AppColors.secondary.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Allocated: ${CurrencyFormatter.format(allocated)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: overAllocated
                                ? AppColors.error
                                : AppColors.primary,
                          ),
                        ),
                        Text(
                          overAllocated
                              ? 'Over by ${CurrencyFormatter.format(allocated - total)}'
                              : 'Unallocated: ${CurrencyFormatter.format(unallocated)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: overAllocated
                                ? AppColors.error
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: total > 0
                            ? (allocated / total).clamp(0.0, 1.0)
                            : 0,
                        minHeight: 7,
                        backgroundColor: Colors.white,
                        color: overAllocated
                            ? AppColors.error
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Divided Parts Header + Smart Split / Add Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Divided Budget Parts',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _applySmartSplit,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: const Text('Smart Split'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: _addEmptyPart,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Part'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_rows.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text(
                    'No divided sub-budgets yet. Tap "Smart Split" or "+ Add Part" to break the monthly budget into individual trackable parts.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                )
              else
                ...List.generate(_rows.length, (i) {
                  final row = _rows[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: row.nameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Part Name',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.limitCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Limit (₹)',
                                  prefixText: '₹',
                                  isDense: true,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove part',
                              onPressed: () {
                                setState(() {
                                  _rows[i].dispose();
                                  _rows.removeAt(i);
                                });
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: AppColors.error,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: FinanceCategories.expenseCategories
                                  .any((c) => c.name == row.category)
                              ? row.category
                              : FinanceCategories.expenseCategories.last.name,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Tracked Expense Category',
                            isDense: true,
                          ),
                          items: FinanceCategories.expenseCategories
                              .map(
                                (c) => DropdownMenuItem<String>(
                                  value: c.name,
                                  child: Row(
                                    children: [
                                      Icon(c.icon, size: 16, color: c.color),
                                      const SizedBox(width: 8),
                                      Text(
                                        c.name,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => row.category = val);
                            }
                          },
                        ),
                      ],
                    ),
                  );
                }),

              const SizedBox(height: 8),
              // Per-Child Overspend Alert Toggles
              Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: AppColors.primary,
                      title: const Text(
                        'In-App Overspend Alerts',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Notify immediately in app when any limit is crossed',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: _alertInApp,
                      onChanged: (v) => setState(() => _alertInApp = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: AppColors.primary,
                      title: const Text(
                        'Gmail Alert (kharchaabook@gmail.com)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Send email alert whenever total or sub-budget crosses',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: _alertEmail,
                      onChanged: (v) => setState(() => _alertEmail = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              KbPrimaryButton(
                label: 'Save Budget & Splits',
                icon: Icons.check_rounded,
                isLoading: isBusy,
                onPressed: isBusy ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
