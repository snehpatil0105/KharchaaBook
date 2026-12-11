import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/core/design_system/app_colors.dart';
import 'package:kharchaabook/core/design_system/app_tokens.dart';
import 'package:kharchaabook/core/design_system/widgets/kb_buttons.dart';
import 'package:kharchaabook/core/utils/currency_formatter.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';

/// Child -> Parent Sub-Budget or Monthly Budget Top-Up Request Modal.
Future<void> showTopUpRequestSheet(
  BuildContext context,
  ChildSupervision supervision,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TopUpRequestSheet(supervision: supervision),
  );
}

class _TopUpRequestSheet extends ConsumerStatefulWidget {
  const _TopUpRequestSheet({required this.supervision});

  final ChildSupervision supervision;

  @override
  ConsumerState<_TopUpRequestSheet> createState() => _TopUpRequestSheetState();
}

class _TopUpRequestSheetState extends ConsumerState<_TopUpRequestSheet> {
  final _amountCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  String? _selectedSubBudgetId; // null = Overall Monthly Budget
  String? _localError;

  @override
  void initState() {
    super.initState();
    if (widget.supervision.subBudgets.isNotEmpty) {
      // Pre-select a crossed sub-budget if one exists, otherwise first sub-budget
      final crossed = widget.supervision.subBudgets.where((s) => s.isCrossed);
      _selectedSubBudgetId = crossed.isNotEmpty
          ? crossed.first.id
          : widget.supervision.subBudgets.first.id;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final reason = _reasonCtrl.text.trim();
    if (amount <= 0) {
      setState(() => _localError = 'Enter a valid extra amount above ₹0.');
      return;
    }
    if (reason.length < 3) {
      setState(
        () => _localError = 'Please add a short reason for your Parent Admin.',
      );
      return;
    }

    setState(() => _localError = null);
    final ok = await ref
        .read(parentalProvider.notifier)
        .requestTopUp(
          subBudgetId: _selectedSubBudgetId,
          requestedAmount: amount,
          reason: reason,
        );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _localError =
            ref.read(parentalProvider).errorMessage ??
            'Unable to send top-up request.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(parentalProvider).isBusy;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 22),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Request Budget Top-Up',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Send a top-up request to ${widget.supervision.parentName} (notified in-app & via KharchaaBook Gmail).',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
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
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            const Text(
              'Which Budget Needs a Top-Up?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String?>(
              initialValue: _selectedSubBudgetId,
              isExpanded: true,
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Overall Monthly Budget (${CurrencyFormatter.format(widget.supervision.monthlyBudget)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...widget.supervision.subBudgets.map(
                  (s) => DropdownMenuItem<String?>(
                    value: s.id,
                    child: Text(
                      '${s.name} (${CurrencyFormatter.format(s.spentAmount)} / ${CurrencyFormatter.format(s.limitAmount)})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _selectedSubBudgetId = v),
            ),
            const SizedBox(height: 12),

            const Text(
              'Extra Amount Needed (₹)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                prefixText: '₹ ',
                hintText: 'e.g. 500',
              ),
            ),
            const SizedBox(height: 12),

            const Text(
              'Reason',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'e.g. Need extra for college textbook & printouts',
              ),
            ),
            const SizedBox(height: 18),

            KbPrimaryButton(
              label: 'Send Top-Up Request',
              icon: Icons.send_rounded,
              isLoading: isBusy,
              onPressed: isBusy ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
