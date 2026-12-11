class SplitParticipantDraft {
  const SplitParticipantDraft({
    required this.friendName,
    required this.shareAmount,
  });

  final String friendName;
  final double shareAmount;

  Map<String, dynamic> toJson() => {
    'friendName': friendName.trim(),
    'shareAmount': shareAmount,
  };
}

class SplitParticipant {
  const SplitParticipant({
    required this.id,
    required this.splitBillId,
    required this.friendName,
    required this.shareAmount,
    required this.status, // pending | awaiting_confirmation | settled
    required this.daysPending,
    required this.isOverdueWeek,
    required this.createdAt,
    this.matchedTransactionId,
    this.matchedAmount,
    this.matchedSender,
    this.matchedAt,
    this.settledVia,
    this.settledAt,
    this.reminderSentAt,
  });

  final String id;
  final String splitBillId;
  final String friendName;
  final double shareAmount;
  final String status;
  final int daysPending;
  final bool isOverdueWeek;
  final DateTime createdAt;
  final String? matchedTransactionId;
  final double? matchedAmount;
  final String? matchedSender;
  final DateTime? matchedAt;
  final String? settledVia;
  final DateTime? settledAt;
  final DateTime? reminderSentAt;

  bool get isAwaitingConfirmation => status == 'awaiting_confirmation';
  bool get isSettled => status == 'settled';
  bool get isPending => status == 'pending';

  factory SplitParticipant.fromJson(Map<String, dynamic> json) =>
      SplitParticipant(
        id: json['id'] as String,
        splitBillId: json['splitBillId'] as String,
        friendName: json['friendName'] as String,
        shareAmount: (json['shareAmount'] as num).toDouble(),
        status: (json['status'] as String?) ?? 'pending',
        daysPending: (json['daysPending'] as num?)?.toInt() ?? 0,
        isOverdueWeek: (json['isOverdueWeek'] as bool?) ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        matchedTransactionId: json['matchedTransactionId'] as String?,
        matchedAmount: (json['matchedAmount'] as num?)?.toDouble(),
        matchedSender: json['matchedSender'] as String?,
        matchedAt: json['matchedAt'] != null
            ? DateTime.parse(json['matchedAt'] as String)
            : null,
        settledVia: json['settledVia'] as String?,
        settledAt: json['settledAt'] != null
            ? DateTime.parse(json['settledAt'] as String)
            : null,
        reminderSentAt: json['reminderSentAt'] != null
            ? DateTime.parse(json['reminderSentAt'] as String)
            : null,
      );
}

class SplitBill {
  const SplitBill({
    required this.id,
    required this.title,
    required this.totalAmount,
    required this.category,
    required this.createdAt,
    required this.participants,
    required this.pendingTotal,
    required this.settledTotal,
    required this.awaitingConfirmationCount,
    required this.allSettled,
    this.transactionId,
  });

  final String id;
  final String? transactionId;
  final String title;
  final double totalAmount;
  final String category;
  final DateTime createdAt;
  final List<SplitParticipant> participants;
  final double pendingTotal;
  final double settledTotal;
  final int awaitingConfirmationCount;
  final bool allSettled;

  factory SplitBill.fromJson(Map<String, dynamic> json) => SplitBill(
    id: json['id'] as String,
    transactionId: json['transactionId'] as String?,
    title: json['title'] as String,
    totalAmount: (json['totalAmount'] as num).toDouble(),
    category: (json['category'] as String?) ?? 'Others',
    createdAt: DateTime.parse(json['createdAt'] as String),
    participants: ((json['participants'] as List<dynamic>?) ?? const [])
        .map((e) => SplitParticipant.fromJson(e as Map<String, dynamic>))
        .toList(),
    pendingTotal: (json['pendingTotal'] as num?)?.toDouble() ?? 0,
    settledTotal: (json['settledTotal'] as num?)?.toDouble() ?? 0,
    awaitingConfirmationCount:
        (json['awaitingConfirmationCount'] as num?)?.toInt() ?? 0,
    allSettled: (json['allSettled'] as bool?) ?? false,
  );
}

class SplitSummary {
  const SplitSummary({
    required this.bills,
    required this.totalPendingAmount,
    required this.awaitingConfirmationCount,
    required this.overdueWeekCount,
    required this.pendingParticipantsCount,
  });

  final List<SplitBill> bills;
  final double totalPendingAmount;
  final int awaitingConfirmationCount;
  final int overdueWeekCount;
  final int pendingParticipantsCount;

  factory SplitSummary.empty() => const SplitSummary(
    bills: [],
    totalPendingAmount: 0,
    awaitingConfirmationCount: 0,
    overdueWeekCount: 0,
    pendingParticipantsCount: 0,
  );

  factory SplitSummary.fromJson(Map<String, dynamic> json) => SplitSummary(
    bills: ((json['bills'] as List<dynamic>?) ?? const [])
        .map((e) => SplitBill.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalPendingAmount: (json['totalPendingAmount'] as num?)?.toDouble() ?? 0,
    awaitingConfirmationCount:
        (json['awaitingConfirmationCount'] as num?)?.toInt() ?? 0,
    overdueWeekCount: (json['overdueWeekCount'] as num?)?.toInt() ?? 0,
    pendingParticipantsCount:
        (json['pendingParticipantsCount'] as num?)?.toInt() ?? 0,
  );
}

class SplitCreditCandidate {
  const SplitCreditCandidate({
    required this.id,
    required this.amount,
    required this.merchant,
    required this.paymentSource,
    required this.occurredAt,
    required this.nameMatches,
    required this.amountMatches,
    required this.matchLabel,
  });

  final String id;
  final double amount;
  final String merchant;
  final String paymentSource;
  final DateTime occurredAt;
  final bool nameMatches;
  final bool amountMatches;
  final String matchLabel;

  factory SplitCreditCandidate.fromJson(Map<String, dynamic> json) =>
      SplitCreditCandidate(
        id: json['id'] as String,
        amount: (json['amount'] as num).toDouble(),
        merchant: (json['merchant'] as String?) ?? 'Unknown Sender',
        paymentSource: (json['paymentSource'] as String?) ?? 'Bank',
        occurredAt: DateTime.parse(json['occurredAt'] as String),
        nameMatches: (json['nameMatches'] as bool?) ?? false,
        amountMatches: (json['amountMatches'] as bool?) ?? false,
        matchLabel: (json['matchLabel'] as String?) ?? 'Other Sender',
      );
}
