import 'package:flutter/material.dart';

class CategoryStyle {
  const CategoryStyle({
    required this.name,
    required this.icon,
    required this.color,
    required this.softBg,
  });

  final String name;
  final IconData icon;
  final Color color;
  final Color softBg;
}

abstract final class FinanceCategories {
  static const List<CategoryStyle> expenseCategories = [
    CategoryStyle(
      name: 'Food & Dining',
      icon: Icons.restaurant_rounded,
      color: Color(0xFF0D9488),
      softBg: Color(0xFFE6FAF5),
    ),
    CategoryStyle(
      name: 'Shopping',
      icon: Icons.shopping_bag_rounded,
      color: Color(0xFF8B5CF6),
      softBg: Color(0xFFF3E8FF),
    ),
    CategoryStyle(
      name: 'Transport',
      icon: Icons.directions_car_rounded,
      color: Color(0xFF3B82F6),
      softBg: Color(0xFFEFF6FF),
    ),
    CategoryStyle(
      name: 'Groceries',
      icon: Icons.local_grocery_store_rounded,
      color: Color(0xFF16A34A),
      softBg: Color(0xFFF0FDF4),
    ),
    CategoryStyle(
      name: 'Bills & Recharge',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFFF59E0B),
      softBg: Color(0xFFFFFBEB),
    ),
    CategoryStyle(
      name: 'Entertainment',
      icon: Icons.movie_rounded,
      color: Color(0xFFEC4899),
      softBg: Color(0xFFFDF2F8),
    ),
    CategoryStyle(
      name: 'Health',
      icon: Icons.medical_services_rounded,
      color: Color(0xFFEF4444),
      softBg: Color(0xFFFEF2F2),
    ),
    CategoryStyle(
      name: 'Education',
      icon: Icons.school_rounded,
      color: Color(0xFF6366F1),
      softBg: Color(0xFFEEF2FF),
    ),
    CategoryStyle(
      name: 'Others',
      icon: Icons.category_rounded,
      color: Color(0xFF64748B),
      softBg: Color(0xFFF1F5F9),
    ),
  ];

  static const List<CategoryStyle> incomeCategories = [
    CategoryStyle(
      name: 'Salary & Income',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFF16A34A),
      softBg: Color(0xFFF0FDF4),
    ),
    CategoryStyle(
      name: 'Pocket Money',
      icon: Icons.savings_rounded,
      color: Color(0xFF0D9488),
      softBg: Color(0xFFE6FAF5),
    ),
    CategoryStyle(
      name: 'Refund & Cashback',
      icon: Icons.replay_rounded,
      color: Color(0xFF059669),
      softBg: Color(0xFFECFDF5),
    ),
    CategoryStyle(
      name: 'Transfer Received',
      icon: Icons.south_west_rounded,
      color: Color(0xFF2563EB),
      softBg: Color(0xFFEFF6FF),
    ),
  ];

  static CategoryStyle styleFor(String name) {
    for (final c in [...expenseCategories, ...incomeCategories]) {
      if (c.name.toLowerCase() == name.toLowerCase()) return c;
    }
    return expenseCategories.last;
  }
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.amount,
    required this.type, // expense, income, refund
    required this.category,
    required this.merchant,
    required this.paymentSource,
    required this.captureMethod, // manual, sms_auto, notification_auto
    required this.occurredAt,
    this.referenceId,
    this.note,
    this.isLockedByParent = false,
    this.categoryLocked = false,
    this.modeLocked = false,
  });

  final String id;
  final double amount;
  final String type;
  final String category;
  final String merchant;
  final String paymentSource;
  final String captureMethod;
  final DateTime occurredAt;
  final String? referenceId;
  final String? note;
  final bool isLockedByParent;
  final bool categoryLocked;
  final bool modeLocked;

  bool get isCredit => type == 'income' || type == 'refund';
  bool get isAutoCaptured => captureMethod != 'manual';

  String get sourceBadgeLabel {
    if (isLockedByParent) return 'Saved by Parent';
    if (captureMethod == 'sms_auto') return 'Auto • $paymentSource SMS';
    if (captureMethod == 'notification_auto') return 'Auto • $paymentSource';
    return paymentSource;
  }

  factory FinanceTransaction.fromJson(Map<String, dynamic> json) {
    final captureMethod = (json['captureMethod'] as String?) ?? 'manual';
    final category = json['category'] as String;
    final paymentSource = json['paymentSource'] as String;
    final isAuto = captureMethod != 'manual';
    return FinanceTransaction(
      id: json['id'] as String,
      amount: (json['amount'] as num).toDouble(),
      type: json['type'] as String,
      category: category,
      merchant: json['merchant'] as String,
      paymentSource: paymentSource,
      captureMethod: captureMethod,
      occurredAt: DateTime.parse(json['occurredAt'] as String),
      referenceId: json['referenceId'] as String?,
      note: json['note'] as String?,
      isLockedByParent: (json['isLockedByParent'] as bool?) ?? false,
      categoryLocked:
          (json['categoryLocked'] as bool?) ??
          (isAuto &&
              category.toLowerCase() != 'others' &&
              category.toLowerCase() != 'transfer received'),
      modeLocked:
          (json['modeLocked'] as bool?) ??
          (captureMethod == 'notification_auto'),
    );
  }

  Map<String, dynamic> toCreateJson() => {
    'amount': amount,
    'type': type,
    'category': category,
    'merchant': merchant,
    'paymentSource': paymentSource,
    'captureMethod': captureMethod,
    if (referenceId != null) 'referenceId': referenceId,
    if (note != null) 'note': note,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'categoryLocked': categoryLocked,
    'modeLocked': modeLocked,
  };
}

class TrendPoint {
  const TrendPoint({
    required this.date,
    required this.label,
    required this.amount,
  });

  final String date;
  final String label;
  final double amount;

  factory TrendPoint.fromJson(Map<String, dynamic> json) => TrendPoint(
    date: json['date'] as String,
    label: json['label'] as String,
    amount: (json['amount'] as num).toDouble(),
  );
}

class CategoryBreakdownItem {
  const CategoryBreakdownItem({
    required this.category,
    required this.amount,
    required this.percentage,
  });

  final String category;
  final double amount;
  final int percentage;

  factory CategoryBreakdownItem.fromJson(Map<String, dynamic> json) =>
      CategoryBreakdownItem(
        category: json['category'] as String,
        amount: (json['amount'] as num).toDouble(),
        percentage: (json['percentage'] as num).toInt(),
      );
}

class ArchivedCategoryTotal {
  const ArchivedCategoryTotal({
    required this.category,
    required this.type,
    required this.amount,
    required this.transactionCount,
  });

  final String category;
  final String type;
  final double amount;
  final int transactionCount;

  factory ArchivedCategoryTotal.fromJson(Map<String, dynamic> json) =>
      ArchivedCategoryTotal(
        category: json['category'] as String,
        type: (json['type'] as String?) ?? 'expense',
        amount: (json['amount'] as num).toDouble(),
        transactionCount: (json['transactionCount'] as num?)?.toInt() ?? 0,
      );
}

class DashboardSummary {
  const DashboardSummary({
    required this.month,
    required this.monthlyBudget,
    required this.totalSpent,
    required this.totalIncome,
    required this.totalSaved,
    required this.remainingBudget,
    required this.budgetUsedPercent,
    required this.autoCapturedCount,
    required this.avgDailySpend,
    required this.sevenDayTrend,
    required this.categoryBreakdown,
    required this.recentTransactions,
    this.archivedCategoryTotals = const [],
    this.budgetLockedByParent = false,
    this.budgetParentName,
  });

  final String month;
  final double monthlyBudget;
  final bool budgetLockedByParent;
  final String? budgetParentName;
  final double totalSpent;
  final double totalIncome;
  final double totalSaved;
  final double remainingBudget;
  final int budgetUsedPercent;
  final int autoCapturedCount;
  final double avgDailySpend;
  final List<TrendPoint> sevenDayTrend;
  final List<CategoryBreakdownItem> categoryBreakdown;
  final List<ArchivedCategoryTotal> archivedCategoryTotals;
  final List<FinanceTransaction> recentTransactions;

  factory DashboardSummary.empty(String month) => DashboardSummary(
    month: month,
    monthlyBudget: 20000,
    totalSpent: 0,
    totalIncome: 0,
    totalSaved: 0,
    remainingBudget: 20000,
    budgetUsedPercent: 0,
    autoCapturedCount: 0,
    avgDailySpend: 0,
    sevenDayTrend: const [],
    categoryBreakdown: const [],
    recentTransactions: const [],
  );

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    return DashboardSummary(
      month: json['month'] as String,
      monthlyBudget: (json['monthlyBudget'] as num).toDouble(),
      budgetLockedByParent: (json['budgetLockedByParent'] as bool?) ?? false,
      budgetParentName: json['budgetParentName'] as String?,
      totalSpent: (json['totalSpent'] as num).toDouble(),
      totalIncome: (json['totalIncome'] as num).toDouble(),
      totalSaved: (json['totalSaved'] as num).toDouble(),
      remainingBudget: (json['remainingBudget'] as num).toDouble(),
      budgetUsedPercent: (json['budgetUsedPercent'] as num).toInt(),
      autoCapturedCount: (json['autoCapturedCount'] as num).toInt(),
      avgDailySpend: (json['avgDailySpend'] as num).toDouble(),
      sevenDayTrend: (json['sevenDayTrend'] as List<dynamic>)
          .map((e) => TrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      categoryBreakdown: (json['categoryBreakdown'] as List<dynamic>)
          .map((e) => CategoryBreakdownItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      archivedCategoryTotals:
          ((json['archivedCategoryTotals'] as List<dynamic>?) ?? const [])
              .map(
                (e) =>
                    ArchivedCategoryTotal.fromJson(e as Map<String, dynamic>),
              )
              .toList(),
      recentTransactions: (json['recentTransactions'] as List<dynamic>)
          .map((e) => FinanceTransaction.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
