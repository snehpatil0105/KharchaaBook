import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/splits/domain/split_models.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';

/// Opens the full Split Bills & Auto-Settlement Matching hub.
Future<void> showSplitBillsSheet(BuildContext context, WidgetRef ref) async {
  await ref.read(splitProvider.notifier).loadSplits();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _SplitBillsHubSheet(),
  );
}

/// Opens the Create Split Bill modal (standalone or pre-filled from an expense).
Future<void> showCreateSplitBillSheet(
  BuildContext context, {
  String? transactionId,
  String? initialTitle,
  double? initialAmount,
  String? initialCategory,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CreateSplitBillSheet(
      transactionId: transactionId,
      initialTitle: initialTitle,
      initialAmount: initialAmount,
      initialCategory: initialCategory,
    ),
  );
}

class _SplitBillsHubSheet extends ConsumerStatefulWidget {
  const _SplitBillsHubSheet();

  @override
  ConsumerState<_SplitBillsHubSheet> createState() =>
      _SplitBillsHubSheetState();
}

class _SplitBillsHubSheetState extends ConsumerState<_SplitBillsHubSheet> {
  bool _pendingOnly = true;

  void _copyReminder(
    BuildContext context,
    SplitBill bill,
    SplitParticipant p,
  ) {
    final text =
        'Hi ${p.friendName}, gentle reminder for ${CurrencyFormatter.format(p.shareAmount)} from our "${bill.title}" split on KharchaaBook. If already paid in cash, let me know!';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Reminder copied for ${p.friendName} — ready to paste!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(splitProvider);
    final notifier = ref.read(splitProvider.notifier);
    final summary = state.summary;
    final visibleBills = _pendingOnly
        ? summary.bills.where((b) => !b.allSettled).toList()
        : summary.bills;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Split Bills & Auto-Match',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Received splits automatically reduce Total Spent',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => showCreateSplitBillSheet(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Split'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Summary Pill Row
            Row(
              children: [
                Expanded(
                  child: _SplitStatChip(
                    label: 'Pending',
                    value: CurrencyFormatter.format(summary.totalPendingAmount),
                    color: AppColors.primary,
                    bg: AppColors.softAccent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SplitStatChip(
                    label: 'To Confirm',
                    value: '${summary.awaitingConfirmationCount}',
                    color: summary.awaitingConfirmationCount > 0
                        ? AppColors.success
                        : AppColors.textSecondary,
                    bg: summary.awaitingConfirmationCount > 0
                        ? AppColors.successSoft
                        : AppColors.background,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SplitStatChip(
                    label: '7d+ Due',
                    value: '${summary.overdueWeekCount}',
                    color: summary.overdueWeekCount > 0
                        ? const Color(0xFFB45309)
                        : AppColors.textSecondary,
                    bg: summary.overdueWeekCount > 0
                        ? const Color(0xFFFFFBEB)
                        : AppColors.background,
                  ),
                ),
              ],
            ),

            if (state.successMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Text(
                  state.successMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.success,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            // Pending vs All Filter Bar + 7-day reminder note
            Row(
              children: [
                ChoiceChip(
                  label: Text(
                    'Pending (${summary.bills.where((b) => !b.allSettled).length})',
                  ),
                  selected: _pendingOnly,
                  selectedColor: AppColors.softAccent,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _pendingOnly
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                  onSelected: (_) => setState(() => _pendingOnly = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('All (${summary.bills.length})'),
                  selected: !_pendingOnly,
                  selectedColor: AppColors.softAccent,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: !_pendingOnly
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                  onSelected: (_) => setState(() => _pendingOnly = false),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (state.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (visibleBills.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      Icons.call_split_rounded,
                      size: 44,
                      color: AppColors.primary.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _pendingOnly
                          ? 'No pending split bills'
                          : 'No split bills yet',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Split any bill across multiple friends. Incoming bank credits (>= share) ask you to confirm once ✓, and pending splits send a 7-day reminder notification.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: visibleBills.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final bill = visibleBills[idx];
                    return Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: bill.awaitingConfirmationCount > 0
                              ? AppColors.successBorder
                              : AppColors.border,
                        ),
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
                                    Text(
                                      bill.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      'Total ${CurrencyFormatter.format(bill.totalAmount)} • ${DateFormat('d MMM').format(bill.createdAt.toLocal())}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (bill.allSettled)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.successSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'All Settled ✓',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.success,
                                    ),
                                  ),
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Delete Split',
                                onPressed: state.isBusy
                                    ? null
                                    : () => notifier.deleteSplitBill(bill.id),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...bill.participants.map(
                            (p) => _ParticipantRow(
                              bill: bill,
                              p: p,
                              busy: state.isBusy,
                              onConfirm: () => notifier.confirmSettlement(p.id),
                              onDismiss: () => notifier.dismissMatch(p.id),
                              onOnline: () => showTagOnlinePaymentSheet(
                                context,
                                bill: bill,
                                participant: p,
                              ),
                              onCash: () => notifier.settleCash(p.id),
                              onCopyReminder: () =>
                                  _copyReminder(context, bill, p),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.bill,
    required this.p,
    required this.busy,
    required this.onConfirm,
    required this.onDismiss,
    required this.onOnline,
    required this.onCash,
    required this.onCopyReminder,
  });

  final SplitBill bill;
  final SplitParticipant p;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;
  final VoidCallback onOnline;
  final VoidCallback onCash;
  final VoidCallback onCopyReminder;

  String _settledLabel() {
    switch (p.settledVia) {
      case 'cash':
        return '✓ Settled via Cash (reduced from spent)';
      case 'online_tagged':
        final sender = p.matchedSender ?? p.friendName;
        final amt = p.matchedAmount != null
            ? ' • ${CurrencyFormatter.format(p.matchedAmount!)}'
            : '';
        return '✓ Paid Online (Tagged: $sender$amt)';
      case 'online_manual':
        return '✓ Paid Online (reduced from spent)';
      default:
        final sender = p.matchedSender ?? p.friendName;
        return '✓ Confirmed Split Repayment ($sender)';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.isAwaitingConfirmation
            ? AppColors.successSoft
            : (p.isOverdueWeek ? const Color(0xFFFFFBEB) : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: p.isAwaitingConfirmation
              ? AppColors.successBorder
              : (p.isOverdueWeek ? const Color(0xFFFDE68A) : AppColors.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                p.isSettled
                    ? Icons.check_circle_rounded
                    : (p.isAwaitingConfirmation
                          ? Icons.mark_chat_read_rounded
                          : Icons.schedule_rounded),
                size: 18,
                color: p.isSettled || p.isAwaitingConfirmation
                    ? AppColors.success
                    : (p.isOverdueWeek
                          ? const Color(0xFFB45309)
                          : AppColors.textSecondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.friendName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    decoration: p.isSettled ? TextDecoration.lineThrough : null,
                    color: p.isSettled
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CurrencyFormatter.format(p.shareAmount),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: p.isSettled
                      ? AppColors.success
                      : AppColors.textPrimary,
                ),
              ),
            ],
          ),

          if (p.isAwaitingConfirmation) ...[
            const SizedBox(height: 6),
            Text(
              'Credit of ${CurrencyFormatter.format(p.matchedAmount ?? p.shareAmount)} received from ${p.matchedSender ?? p.friendName}. Is this the split repayment for ${CurrencyFormatter.format(p.shareAmount)}?',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.success,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : onConfirm,
                  icon: const Icon(Icons.check_rounded, size: 15),
                  label: const Text('Yes, Mark Paid ✓'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: busy ? null : onDismiss,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('No, Not Split'),
                ),
                TextButton(
                  onPressed: busy ? null : onOnline,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tag Other'),
                ),
              ],
            ),
          ] else if (p.isSettled) ...[
            const SizedBox(height: 3),
            Text(
              _settledLabel(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.success,
              ),
            ),
          ] else ...[
            const SizedBox(height: 5),
            if (p.isOverdueWeek)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Pending ${p.daysPending} days (7+ days) — Paid online or in cash?',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : onOnline,
                  icon: const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 14,
                  ),
                  label: const Text('Paid Online'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : onCash,
                  icon: const Icon(Icons.payments_outlined, size: 14),
                  label: const Text('Paid in Cash'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: onCopyReminder,
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text('Remind'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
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
          ],
        ],
      ),
    );
  }
}

class _SplitStatChip extends StatelessWidget {
  const _SplitStatChip({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendRowControllers {
  _FriendRowControllers({String name = '', String amount = ''})
    : nameCtrl = TextEditingController(text: name),
      amountCtrl = TextEditingController(text: amount);

  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}

class _CreateSplitBillSheet extends ConsumerStatefulWidget {
  const _CreateSplitBillSheet({
    this.transactionId,
    this.initialTitle,
    this.initialAmount,
    this.initialCategory,
  });

  final String? transactionId;
  final String? initialTitle;
  final double? initialAmount;
  final String? initialCategory;

  @override
  ConsumerState<_CreateSplitBillSheet> createState() =>
      _CreateSplitBillSheetState();
}

class _CreateSplitBillSheetState extends ConsumerState<_CreateSplitBillSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _totalCtrl;
  late String _category;
  bool _equalSplit = true;
  final List<_FriendRowControllers> _friends = [_FriendRowControllers()];
  String? _localError;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.initialTitle ?? '');
    _totalCtrl = TextEditingController(
      text: widget.initialAmount != null
          ? widget.initialAmount!.toStringAsFixed(0)
          : '',
    );
    _category =
        widget.initialCategory ?? FinanceCategories.expenseCategories.first.name;
    _recomputeEqual();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _totalCtrl.dispose();
    for (final f in _friends) {
      f.dispose();
    }
    super.dispose();
  }

  void _recomputeEqual() {
    if (!_equalSplit) return;
    final total = double.tryParse(_totalCtrl.text.trim()) ?? 0;
    if (total <= 0 || _friends.isEmpty) return;
    final perPerson = (total / (_friends.length + 1)).round();
    for (final f in _friends) {
      f.amountCtrl.text = perPerson > 0 ? '$perPerson' : '';
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final total = double.tryParse(_totalCtrl.text.trim()) ?? 0;
    if (title.isEmpty || total <= 0) {
      setState(() => _localError = 'Enter a bill title and valid total amount.');
      return;
    }

    final drafts = <SplitParticipantDraft>[];
    var friendsSum = 0.0;
    for (final f in _friends) {
      final name = f.nameCtrl.text.trim();
      final share = double.tryParse(f.amountCtrl.text.trim()) ?? 0;
      if (name.isEmpty || share <= 0) {
        setState(
          () => _localError =
              'Enter each friend/sender name and share amount above ₹0.',
        );
        return;
      }
      friendsSum += share;
      drafts.add(SplitParticipantDraft(friendName: name, shareAmount: share));
    }

    if (friendsSum > total + 0.01) {
      setState(
        () => _localError =
            'Friends total (${CurrencyFormatter.format(friendsSum)}) cannot exceed total bill (${CurrencyFormatter.format(total)}).',
      );
      return;
    }

    setState(() => _localError = null);
    final ok = await ref
        .read(splitProvider.notifier)
        .createSplitBill(
          transactionId: widget.transactionId,
          title: title,
          totalAmount: total,
          category: _category,
          participants: drafts,
        );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _localError =
            ref.read(splitProvider).errorMessage ?? 'Could not save split bill.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(splitProvider).isBusy;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
              const Text(
                'Save as Split Bill',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const Text(
                'Choose Equal or Custom amounts. Any credit received from a friend’s name notifies you to confirm if it’s a split repayment.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),

              if (_localError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.errorBorder),
                  ),
                  child: Text(
                    _localError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Bill Title',
                        hintText: 'e.g. Pizza Dinner',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _totalCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Total (₹)',
                        prefixText: '₹',
                      ),
                      onChanged: (_) => setState(_recomputeEqual),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('Equal Split'),
                    selected: _equalSplit,
                    selectedColor: AppColors.softAccent,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _equalSplit
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _equalSplit = true;
                        _recomputeEqual();
                      });
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Custom Amounts'),
                    selected: !_equalSplit,
                    selectedColor: AppColors.softAccent,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: !_equalSplit
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _equalSplit = false),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _friends.add(_FriendRowControllers());
                        _recomputeEqual();
                      });
                    },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                    label: const Text('Add Friend'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (_) {
                  final total = double.tryParse(_totalCtrl.text.trim()) ?? 0;
                  if (total <= 0) return const SizedBox.shrink();
                  final friendsTotal = _friends.fold<double>(
                    0,
                    (sum, f) =>
                        sum + (double.tryParse(f.amountCtrl.text.trim()) ?? 0),
                  );
                  final yourShare = total - friendsTotal;
                  final over = yourShare < -0.01;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: over
                            ? AppColors.errorSoft
                            : AppColors.softAccent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: over
                              ? AppColors.errorBorder
                              : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        over
                            ? 'Friends total (${CurrencyFormatter.format(friendsTotal)}) exceeds bill total by ${CurrencyFormatter.format(-yourShare)}'
                            : '${_equalSplit ? 'Equal' : 'Custom'} split among ${_friends.length + 1} people • Your share: ${CurrencyFormatter.format(yourShare < 0 ? 0 : yourShare)} • Friends owe: ${CurrencyFormatter.format(friendsTotal)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: over ? AppColors.error : AppColors.primary,
                        ),
                      ),
                    ),
                  );
                },
              ),

              ...List.generate(_friends.length, (i) {
                final f = _friends[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: f.nameCtrl,
                          decoration: InputDecoration(
                            labelText: 'Friend / Sender ${i + 1}',
                            hintText: 'e.g. Riya Sharma',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: f.amountCtrl,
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
                      if (_friends.length > 1)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() {
                              _friends[i].dispose();
                              _friends.removeAt(i);
                              _recomputeEqual();
                            });
                          },
                          icon: const Icon(
                            Icons.remove_circle_outline_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                        ),
                    ],
                  ),
                );
              }),

              const SizedBox(height: 14),
              KbPrimaryButton(
                label: 'Save Split Bill',
                icon: Icons.call_split_rounded,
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

/// Modal allowing the user to settle a split via Online Payment by tagging
/// an incoming credit transaction (with name-matching hints, while also
/// supporting payments received from a different sender name).
Future<void> showTagOnlinePaymentSheet(
  BuildContext context, {
  required SplitBill bill,
  required SplitParticipant participant,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) =>
        _TagOnlinePaymentSheet(bill: bill, participant: participant),
  );
}

class _TagOnlinePaymentSheet extends ConsumerStatefulWidget {
  const _TagOnlinePaymentSheet({
    required this.bill,
    required this.participant,
  });

  final SplitBill bill;
  final SplitParticipant participant;

  @override
  ConsumerState<_TagOnlinePaymentSheet> createState() =>
      _TagOnlinePaymentSheetState();
}

class _TagOnlinePaymentSheetState
    extends ConsumerState<_TagOnlinePaymentSheet> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<SplitCreditCandidate> _candidates = const [];
  String? _selectedTxId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(splitProvider.notifier)
          .fetchCandidateCredits(widget.participant.id);
      if (!mounted) return;
      setState(() {
        _candidates = list;
        if (list.isNotEmpty &&
            (list.first.nameMatches || list.first.amountMatches)) {
          _selectedTxId = list.first.id;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _submit({String? txId}) async {
    setState(() => _submitting = true);
    final ok = await ref
        .read(splitProvider.notifier)
        .settleOnline(widget.participant.id, transactionId: txId);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _error =
            ref.read(splitProvider).errorMessage ??
            'Could not tag online payment.',
      );
    }
  }

  Color _badgeColor(String label) {
    switch (label) {
      case 'Best Match':
        return AppColors.success;
      case 'Name Match':
        return AppColors.primary;
      case 'Amount Match':
        return const Color(0xFFB45309);
      default:
        return AppColors.textSecondary;
    }
  }

  Color _badgeBg(String label) {
    switch (label) {
      case 'Best Match':
        return AppColors.successSoft;
      case 'Name Match':
        return AppColors.softAccent;
      case 'Amount Match':
        return const Color(0xFFFFFBEB);
      default:
        return AppColors.background;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.participant;
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _candidates
        : _candidates.where((c) {
            return c.merchant.toLowerCase().contains(query) ||
                c.paymentSource.toLowerCase().contains(query) ||
                c.amount.toStringAsFixed(0).contains(query);
          }).toList();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 4, 18, bottomInset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tag Online Payment • ${p.friendName}',
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Share: ${CurrencyFormatter.format(p.shareAmount)} for "${widget.bill.title}". Pick the received payment below — even if sent from a different name.',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search sender name, bank, or amount...',
                prefixIcon: Icon(Icons.search_rounded, size: 19),
                isDense: true,
              ),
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
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 22),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 38,
                      color: AppColors.textSecondary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'No untagged credit payments found.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Once an incoming bank credit message arrives, it will appear here to tag. You can also mark paid online manually below.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final c = filtered[i];
                    final selected = _selectedTxId == c.id;
                    return InkWell(
                      onTap: () => setState(() => _selectedTxId = c.id),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.softAccent
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? AppColors.primary
                                : AppColors.border,
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 20,
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          c.merchant,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _badgeBg(c.matchLabel),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          c.matchLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: _badgeColor(c.matchLabel),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${c.paymentSource} • ${DateFormat('d MMM, h:mm a').format(c.occurredAt.toLocal())}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '+${CurrencyFormatter.format(c.amount)}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _submitting || _selectedTxId == null
                  ? null
                  : () => _submit(txId: _selectedTxId),
              icon: const Icon(Icons.check_rounded, size: 17),
              label: Text(
                _submitting
                    ? 'Tagging...'
                    : 'Tag Selected Payment & Mark Paid ✓',
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _submitting ? null : () => _submit(txId: null),
              child: const Text(
                'Mark Paid Online (Without Tagging SMS)',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
