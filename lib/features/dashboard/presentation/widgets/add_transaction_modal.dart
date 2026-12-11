import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/splits/domain/split_models.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';
import 'package:kharchaabook/features/splits/presentation/widgets/split_bills_sheet.dart';

/// Modal bottom sheet to add or edit an Expense / Income / Refund transaction.
Future<void> showAddTransactionModal(
  BuildContext context, {
  String initialType = 'expense',
  FinanceTransaction? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _AddTransactionSheet(
      initialType: existing?.type ?? initialType,
      existing: existing,
    ),
  );
}

class _AddTransactionSheet extends ConsumerStatefulWidget {
  const _AddTransactionSheet({required this.initialType, this.existing});
  final String initialType;
  final FinanceTransaction? existing;

  @override
  ConsumerState<_AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<_AddTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final List<({TextEditingController name, TextEditingController share})>
  _splitFriends = [
    (name: TextEditingController(), share: TextEditingController()),
  ];

  late String _type;
  late String _category;
  late String _paymentSource;
  late DateTime _occurredAt;
  bool _saving = false;
  bool _splitEnabled = false;
  bool _equalSplit = true;
  String? _splitError;

  static const _basePaymentSources = [
    'Google Pay',
    'PhonePe',
    'Paytm',
    'BHIM UPI',
    'Amazon Pay',
    'CRED',
    'UPI',
    'Bank Transfer',
    'Debit/Credit Card',
    'Cash',
  ];

  bool get _isAutoCaptured => widget.existing?.isAutoCaptured ?? false;
  bool get _isCategoryLocked =>
      _isAutoCaptured && (widget.existing?.categoryLocked ?? false);
  bool get _isModeLocked =>
      _isAutoCaptured && (widget.existing?.modeLocked ?? false);

  List<String> get _availablePaymentSources {
    final list = List<String>.from(_basePaymentSources);
    if (_paymentSource.isNotEmpty && !list.contains(_paymentSource)) {
      list.insert(0, _paymentSource);
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? widget.initialType;
    _category =
        ex?.category ??
        (_type == 'expense'
            ? FinanceCategories.expenseCategories.first.name
            : FinanceCategories.incomeCategories.first.name);
    _paymentSource = (ex?.paymentSource.trim().isNotEmpty == true)
        ? ex!.paymentSource.trim()
        : 'Google Pay';
    _occurredAt = ex?.occurredAt ?? DateTime.now();
    if (ex != null) {
      _amountCtrl.text = ex.amount.toStringAsFixed(
        ex.amount.truncateToDouble() == ex.amount ? 0 : 2,
      );
      _merchantCtrl.text = ex.merchant;
      _noteCtrl.text = ex.note ?? '';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _noteCtrl.dispose();
    for (final f in _splitFriends) {
      f.name.dispose();
      f.share.dispose();
    }
    super.dispose();
  }

  void _recomputeEqualSplit() {
    if (!_equalSplit) return;
    final total =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0;
    if (total <= 0 || _splitFriends.isEmpty) return;
    final perPerson = (total / (_splitFriends.length + 1)).round();
    for (final f in _splitFriends) {
      f.share.text = perPerson > 0 ? '$perPerson' : '';
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;

    final amount = double.parse(_amountCtrl.text.trim().replaceAll(',', ''));
    final ex = widget.existing;
    final splitDrafts = <SplitParticipantDraft>[];

    if (ex == null && _type == 'expense' && _splitEnabled) {
      var friendsSum = 0.0;
      for (final f in _splitFriends) {
        final name = f.name.text.trim();
        final share = double.tryParse(f.share.text.trim()) ?? 0;
        if (name.isEmpty || share <= 0) {
          setState(
            () => _splitError =
                'Enter each friend name and a share amount above ₹0.',
          );
          return;
        }
        friendsSum += share;
        splitDrafts.add(
          SplitParticipantDraft(friendName: name, shareAmount: share),
        );
      }
      if (friendsSum > amount + 0.01) {
        setState(
          () => _splitError =
              'Friends total (${CurrencyFormatter.format(friendsSum)}) exceeds bill total (${CurrencyFormatter.format(amount)}).',
        );
        return;
      }
    }

    setState(() {
      _saving = true;
      _splitError = null;
    });

    final tx = FinanceTransaction(
      id: ex?.id ?? '',
      amount: _isAutoCaptured ? ex!.amount : amount,
      type: _isAutoCaptured ? ex!.type : _type,
      category: _isCategoryLocked ? ex!.category : _category,
      merchant: _isAutoCaptured ? ex!.merchant : _merchantCtrl.text.trim(),
      paymentSource: _isModeLocked ? ex!.paymentSource : _paymentSource,
      captureMethod: ex?.captureMethod ?? 'manual',
      occurredAt: _isAutoCaptured ? ex!.occurredAt : _occurredAt,
      referenceId: ex?.referenceId,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      categoryLocked: ex?.categoryLocked ?? false,
      modeLocked: ex?.modeLocked ?? false,
    );

    final res = await ref
        .read(dashboardProvider.notifier)
        .saveTransaction(tx, isEdit: ex != null);

    if (res.ok &&
        ex == null &&
        _type == 'expense' &&
        _splitEnabled &&
        splitDrafts.isNotEmpty) {
      await ref
          .read(splitProvider.notifier)
          .createSplitBill(
            transactionId: res.transactionId,
            title: _merchantCtrl.text.trim(),
            totalAmount: amount,
            category: _category,
            participants: splitDrafts,
          );
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ex == null
                ? (_splitEnabled
                      ? 'Expense & Split Bill saved!'
                      : 'Transaction added successfully!')
                : 'Transaction updated!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = _type == 'expense'
        ? FinanceCategories.expenseCategories
        : FinanceCategories.incomeCategories;
    if (!categories.any((c) => c.name == _category)) {
      _category = categories.first.name;
    }

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.existing == null
                    ? 'Add Transaction'
                    : (_isAutoCaptured
                          ? 'Auto-Captured Transaction'
                          : 'Edit Transaction'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (_isAutoCaptured) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softAccent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.secondary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isCategoryLocked && _isModeLocked
                              ? 'Verified from payment alert. Category & Mode were auto-decoded and are locked.'
                              : 'Amount & Payee are locked from alert. You can set ${_isCategoryLocked ? '' : 'Category'}${!_isCategoryLocked && !_isModeLocked ? ' & ' : ''}${_isModeLocked ? '' : 'Mode'} and Note.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              IgnorePointer(
                ignoring: _isAutoCaptured,
                child: Opacity(
                  opacity: _isAutoCaptured ? 0.65 : 1.0,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'expense',
                        label: Text('Expense'),
                        icon: Icon(Icons.arrow_upward_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: 'income',
                        label: Text('Income'),
                        icon: Icon(Icons.arrow_downward_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: 'refund',
                        label: Text('Refund'),
                        icon: Icon(Icons.replay_rounded, size: 16),
                      ),
                    ],
                    selected: {_type},
                    onSelectionChanged: _isAutoCaptured
                        ? null
                        : (s) => setState(() {
                            _type = s.first;
                            _category = _type == 'expense'
                                ? FinanceCategories.expenseCategories.first.name
                                : FinanceCategories.incomeCategories.first.name;
                          }),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amountCtrl,
                readOnly: _isAutoCaptured,
                enabled: !_isAutoCaptured,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (₹)',
                  prefixIcon: const Icon(Icons.currency_rupee_rounded),
                  suffixIcon: _isAutoCaptured
                      ? const Icon(Icons.lock_outline_rounded, size: 18)
                      : null,
                ),
                onChanged: (_) => setState(_recomputeEqualSplit),
                validator: (v) {
                  final val = double.tryParse((v ?? '').replaceAll(',', ''));
                  if (val == null || val <= 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _merchantCtrl,
                readOnly: _isAutoCaptured,
                enabled: !_isAutoCaptured,
                decoration: InputDecoration(
                  labelText: 'Merchant / Title',
                  hintText: 'e.g. Swiggy, Uber Auto, Salary',
                  prefixIcon: const Icon(Icons.storefront_outlined),
                  suffixIcon: _isAutoCaptured
                      ? const Icon(Icons.lock_outline_rounded, size: 18)
                      : null,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _isCategoryLocked
                            ? 'Category (Auto)'
                            : 'Category',
                        suffixIcon: _isCategoryLocked
                            ? const Icon(Icons.lock_outline_rounded, size: 16)
                            : null,
                      ),
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.name,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isCategoryLocked
                          ? null
                          : (v) {
                              if (v != null) setState(() => _category = v);
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _paymentSource,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _isModeLocked ? 'Mode (Verified)' : 'Mode',
                        suffixIcon: _isModeLocked
                            ? const Icon(Icons.lock_outline_rounded, size: 16)
                            : null,
                      ),
                      items: _availablePaymentSources
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: _isModeLocked
                          ? null
                          : (v) {
                              if (v != null) {
                                setState(() => _paymentSource = v);
                              }
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isAutoCaptured
                    ? null
                    : () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _occurredAt,
                          firstDate: DateTime(2023),
                          lastDate: DateTime.now().add(
                            const Duration(days: 30),
                          ),
                        );
                        if (picked != null) {
                          setState(() {
                            _occurredAt = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              _occurredAt.hour,
                              _occurredAt.minute,
                            );
                          });
                        }
                      },
                icon: Icon(
                  _isAutoCaptured
                      ? Icons.lock_outline_rounded
                      : Icons.calendar_today_rounded,
                  size: 16,
                ),
                label: Text(DateFormat('dd MMM yyyy').format(_occurredAt)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (Optional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              if (widget.existing == null && _type == 'expense') ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _splitEnabled
                        ? AppColors.softAccent
                        : AppColors.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _splitEnabled
                          ? AppColors.primary
                          : AppColors.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.primary,
                        title: const Text(
                          'Split this bill with friends',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Equal or custom amounts • tracks incoming credits',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _splitEnabled,
                        onChanged: (v) => setState(() {
                          _splitEnabled = v;
                          if (v) _recomputeEqualSplit();
                        }),
                      ),
                      if (_splitEnabled) ...[
                        if (_splitError != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              _splitError!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ],
                        Row(
                          children: [
                            ChoiceChip(
                              label: const Text('Equal Split'),
                              selected: _equalSplit,
                              selectedColor: Colors.white,
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _equalSplit
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                              ),
                              onSelected: (_) => setState(() {
                                _equalSplit = true;
                                _recomputeEqualSplit();
                              }),
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('Custom Split'),
                              selected: !_equalSplit,
                              selectedColor: Colors.white,
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: !_equalSplit
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                              ),
                              onSelected: (_) =>
                                  setState(() => _equalSplit = false),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () => setState(() {
                                _splitFriends.add((
                                  name: TextEditingController(),
                                  share: TextEditingController(),
                                ));
                                _recomputeEqualSplit();
                              }),
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 14,
                              ),
                              label: const Text('Add'),
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ...List.generate(_splitFriends.length, (i) {
                          final f = _splitFriends[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: f.name,
                                    decoration: InputDecoration(
                                      labelText: 'Friend ${i + 1}',
                                      hintText: 'e.g. Riya',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: f.share,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (_) {
                                      if (_equalSplit) {
                                        setState(() => _equalSplit = false);
                                      } else {
                                        setState(() {});
                                      }
                                    },
                                    decoration: const InputDecoration(
                                      labelText: 'Share (₹)',
                                      prefixText: '₹',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (_splitFriends.length > 1)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() {
                                      _splitFriends[i].name.dispose();
                                      _splitFriends[i].share.dispose();
                                      _splitFriends.removeAt(i);
                                      _recomputeEqualSplit();
                                    }),
                                    icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      size: 18,
                                      color: AppColors.error,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }),
                        Builder(
                          builder: (_) {
                            final total =
                                double.tryParse(
                                  _amountCtrl.text.trim().replaceAll(',', ''),
                                ) ??
                                0;
                            if (total <= 0) return const SizedBox.shrink();
                            final friendsTotal = _splitFriends.fold<double>(
                              0,
                              (sum, f) =>
                                  sum +
                                  (double.tryParse(f.share.text.trim()) ?? 0),
                            );
                            final yourShare = total - friendsTotal;
                            final over = yourShare < -0.01;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                over
                                    ? 'Friends total exceeds bill by ${CurrencyFormatter.format(-yourShare)}'
                                    : 'Your share: ${CurrencyFormatter.format(yourShare < 0 ? 0 : yourShare)} • Friends owe: ${CurrencyFormatter.format(friendsTotal)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: over
                                      ? AppColors.error
                                      : AppColors.primary,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.existing == null
                            ? (_splitEnabled
                                  ? 'Save Expense & Split Bill'
                                  : 'Save Transaction')
                            : 'Update Transaction',
                      ),
              ),
              if (widget.existing != null && _type == 'expense') ...[
                const SizedBox(height: 8),
                Builder(
                  builder: (ctx) {
                    final ex = widget.existing!;
                    final alreadySplit = ref
                        .watch(splitProvider)
                        .summary
                        .bills
                        .any((b) => b.transactionId == ex.id);
                    if (alreadySplit) {
                      return OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          showSplitBillsSheet(context, ref);
                        },
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 17,
                          color: AppColors.success,
                        ),
                        label: const Text(
                          'Already Split — View in Split Bills',
                        ),
                      );
                    }
                    return OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        showCreateSplitBillSheet(
                          context,
                          transactionId: ex.id,
                          initialTitle: ex.merchant,
                          initialAmount: ex.amount,
                          initialCategory: ex.category,
                        );
                      },
                      icon: const Icon(Icons.call_split_rounded, size: 17),
                      label: const Text('Split This Bill With Friends'),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal to edit Monthly Budget & Sync Settings.
Future<void> showEditBudgetDialog(
  BuildContext context,
  WidgetRef ref,
  double currentBudget,
) async {
  final ctrl = TextEditingController(text: currentBudget.toStringAsFixed(0));
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Set Monthly Budget'),
      content: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Monthly Limit (₹)',
          prefixIcon: Icon(Icons.currency_rupee_rounded),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (saved == true) {
    final val = double.tryParse(ctrl.text.trim().replaceAll(',', ''));
    if (val != null && val > 0) {
      await ref.read(dashboardProvider.notifier).updateMonthlyBudget(val);
    }
  }
}

/// Reusable transaction list row matching Option A & Option B aesthetics.
class TransactionRowTile extends StatelessWidget {
  const TransactionRowTile({
    super.key,
    required this.tx,
    required this.onTap,
    this.onDelete,
  });

  final FinanceTransaction tx;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final txDay = DateTime(local.year, local.month, local.day);
    if (txDay == today) {
      return 'Today, ${DateFormat('h:mm a').format(local)}';
    }
    if (txDay == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, ${DateFormat('h:mm a').format(local)}';
    }
    return DateFormat('dd MMM, h:mm a').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final style = FinanceCategories.styleFor(tx.category);
    final row = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: style.softBg,
                shape: BoxShape.circle,
              ),
              child: Icon(style.icon, color: style.color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.merchant,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${tx.sourceBadgeLabel} • ${_formatDateTime(tx.occurredAt)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              CurrencyFormatter.formatSigned(tx.amount, isCredit: tx.isCredit),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: tx.isCredit ? AppColors.success : AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );

    if (onDelete == null) return row;

    return Dismissible(
      key: ValueKey(tx.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: AppColors.errorSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
      ),
      onDismissed: (_) => onDelete!(),
      child: row,
    );
  }
}
