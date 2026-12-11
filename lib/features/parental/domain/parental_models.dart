class ParentalProfile {
  const ParentalProfile({
    required this.enabled,
    required this.role,
    required this.familyName,
    required this.inAppAlertsEnabled,
    required this.emailAlertsEnabled,
  });

  final bool enabled;
  final String role; // 'none' | 'parent' | 'child'
  final String familyName;
  final bool inAppAlertsEnabled;
  final bool emailAlertsEnabled;

  factory ParentalProfile.empty() => const ParentalProfile(
    enabled: false,
    role: 'none',
    familyName: 'My Family',
    inAppAlertsEnabled: true,
    emailAlertsEnabled: true,
  );

  factory ParentalProfile.fromJson(Map<String, dynamic> json) =>
      ParentalProfile(
        enabled: (json['enabled'] as bool?) ?? false,
        role: (json['role'] as String?) ?? 'none',
        familyName: (json['familyName'] as String?) ?? 'My Family',
        inAppAlertsEnabled: (json['inAppAlertsEnabled'] as bool?) ?? true,
        emailAlertsEnabled: (json['emailAlertsEnabled'] as bool?) ?? true,
      );
}

class FamilySummary {
  const FamilySummary({
    required this.totalAllocatedBudget,
    required this.totalSpent,
    required this.remainingBudget,
    required this.usedPercent,
    required this.totalMembers,
    required this.overspentMembersCount,
  });

  final double totalAllocatedBudget;
  final double totalSpent;
  final double remainingBudget;
  final int usedPercent;
  final int totalMembers;
  final int overspentMembersCount;

  factory FamilySummary.empty() => const FamilySummary(
    totalAllocatedBudget: 0,
    totalSpent: 0,
    remainingBudget: 0,
    usedPercent: 0,
    totalMembers: 0,
    overspentMembersCount: 0,
  );

  factory FamilySummary.fromJson(Map<String, dynamic> json) => FamilySummary(
    totalAllocatedBudget:
        (json['totalAllocatedBudget'] as num?)?.toDouble() ?? 0,
    totalSpent: (json['totalSpent'] as num?)?.toDouble() ?? 0,
    remainingBudget: (json['remainingBudget'] as num?)?.toDouble() ?? 0,
    usedPercent: (json['usedPercent'] as num?)?.toInt() ?? 0,
    totalMembers: (json['totalMembers'] as num?)?.toInt() ?? 0,
    overspentMembersCount:
        (json['overspentMembersCount'] as num?)?.toInt() ?? 0,
  );
}

class SubBudgetProgress {
  const SubBudgetProgress({
    required this.id,
    required this.name,
    required this.category,
    required this.limitAmount,
    required this.spentAmount,
    required this.remainingAmount,
    required this.usedPercent,
    required this.isCrossed,
  });

  final String id;
  final String name;
  final String category;
  final double limitAmount;
  final double spentAmount;
  final double remainingAmount;
  final int usedPercent;
  final bool isCrossed;

  factory SubBudgetProgress.fromJson(Map<String, dynamic> json) =>
      SubBudgetProgress(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String,
        limitAmount: (json['limitAmount'] as num).toDouble(),
        spentAmount: (json['spentAmount'] as num).toDouble(),
        remainingAmount: (json['remainingAmount'] as num).toDouble(),
        usedPercent: (json['usedPercent'] as num).toInt(),
        isCrossed: (json['isCrossed'] as bool?) ?? false,
      );
}

class SubBudgetDraft {
  const SubBudgetDraft({
    required this.name,
    required this.category,
    required this.limitAmount,
  });

  final String name;
  final String category;
  final double limitAmount;

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'category': category.trim(),
    'limitAmount': limitAmount,
  };
}

class CategorySpendSummary {
  const CategorySpendSummary({
    required this.category,
    required this.amount,
    required this.percentage,
    required this.transactionCount,
  });

  final String category;
  final double amount;
  final int percentage;
  final int transactionCount;

  factory CategorySpendSummary.fromJson(Map<String, dynamic> json) =>
      CategorySpendSummary(
        category: json['category'] as String,
        amount: (json['amount'] as num).toDouble(),
        percentage: (json['percentage'] as num).toInt(),
        transactionCount: (json['transactionCount'] as num?)?.toInt() ?? 0,
      );
}

class ChildNode {
  const ChildNode({
    required this.linkId,
    required this.childUserId,
    required this.childName,
    required this.childEmail,
    required this.relationship,
    required this.verifiedAt,
    required this.monthlyBudget,
    required this.totalSpent,
    required this.remainingBudget,
    required this.usedPercent,
    required this.isOverallCrossed,
    required this.alertInApp,
    required this.alertEmail,
    required this.totalSubAllocated,
    required this.unallocatedBudget,
    required this.subBudgets,
    required this.categoryBreakdown,
  });

  final String linkId;
  final String childUserId;
  final String childName;
  final String childEmail;
  final String relationship;
  final DateTime verifiedAt;
  final double monthlyBudget;
  final double totalSpent;
  final double remainingBudget;
  final int usedPercent;
  final bool isOverallCrossed;
  final bool alertInApp;
  final bool alertEmail;
  final double totalSubAllocated;
  final double unallocatedBudget;
  final List<SubBudgetProgress> subBudgets;
  final List<CategorySpendSummary> categoryBreakdown;

  bool get hasAnyOverspend =>
      isOverallCrossed || subBudgets.any((s) => s.isCrossed);

  factory ChildNode.fromJson(Map<String, dynamic> json) => ChildNode(
    linkId: json['linkId'] as String,
    childUserId: json['childUserId'] as String,
    childName: json['childName'] as String,
    childEmail: json['childEmail'] as String,
    relationship: (json['relationship'] as String?) ?? 'Child',
    verifiedAt: DateTime.parse(json['verifiedAt'] as String),
    monthlyBudget: (json['monthlyBudget'] as num).toDouble(),
    totalSpent: (json['totalSpent'] as num).toDouble(),
    remainingBudget: (json['remainingBudget'] as num).toDouble(),
    usedPercent: (json['usedPercent'] as num).toInt(),
    isOverallCrossed: (json['isOverallCrossed'] as bool?) ?? false,
    alertInApp: (json['alertInApp'] as bool?) ?? true,
    alertEmail: (json['alertEmail'] as bool?) ?? true,
    totalSubAllocated: (json['totalSubAllocated'] as num?)?.toDouble() ?? 0,
    unallocatedBudget: (json['unallocatedBudget'] as num?)?.toDouble() ?? 0,
    subBudgets: ((json['subBudgets'] as List<dynamic>?) ?? const [])
        .map((e) => SubBudgetProgress.fromJson(e as Map<String, dynamic>))
        .toList(),
    categoryBreakdown:
        ((json['categoryBreakdown'] as List<dynamic>?) ?? const [])
            .map(
              (e) => CategorySpendSummary.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
  );
}

class ChildSupervision {
  const ChildSupervision({
    required this.linkId,
    required this.parentUserId,
    required this.parentName,
    required this.parentEmail,
    required this.relationship,
    required this.verifiedAt,
    required this.monthlyBudget,
    required this.totalSpent,
    required this.remainingBudget,
    required this.usedPercent,
    required this.isOverallCrossed,
    required this.alertInApp,
    required this.alertEmail,
    required this.totalSubAllocated,
    required this.unallocatedBudget,
    required this.subBudgets,
  });

  final String linkId;
  final String parentUserId;
  final String parentName;
  final String parentEmail;
  final String relationship;
  final DateTime verifiedAt;
  final double monthlyBudget;
  final double totalSpent;
  final double remainingBudget;
  final int usedPercent;
  final bool isOverallCrossed;
  final bool alertInApp;
  final bool alertEmail;
  final double totalSubAllocated;
  final double unallocatedBudget;
  final List<SubBudgetProgress> subBudgets;

  factory ChildSupervision.fromJson(Map<String, dynamic> json) =>
      ChildSupervision(
        linkId: json['linkId'] as String,
        parentUserId: json['parentUserId'] as String,
        parentName: json['parentName'] as String,
        parentEmail: json['parentEmail'] as String,
        relationship: (json['relationship'] as String?) ?? 'Child',
        verifiedAt: DateTime.parse(json['verifiedAt'] as String),
        monthlyBudget: (json['monthlyBudget'] as num).toDouble(),
        totalSpent: (json['totalSpent'] as num).toDouble(),
        remainingBudget: (json['remainingBudget'] as num).toDouble(),
        usedPercent: (json['usedPercent'] as num).toInt(),
        isOverallCrossed: (json['isOverallCrossed'] as bool?) ?? false,
        alertInApp: (json['alertInApp'] as bool?) ?? true,
        alertEmail: (json['alertEmail'] as bool?) ?? true,
        totalSubAllocated:
            (json['totalSubAllocated'] as num?)?.toDouble() ?? 0,
        unallocatedBudget:
            (json['unallocatedBudget'] as num?)?.toDouble() ?? 0,
        subBudgets: ((json['subBudgets'] as List<dynamic>?) ?? const [])
            .map((e) => SubBudgetProgress.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class PendingInvite {
  const PendingInvite({
    required this.inviteId,
    required this.otherPartyName,
    required this.otherPartyEmail,
    required this.otherPartyEmailMasked,
    required this.relationship,
    required this.expiresAt,
    required this.resendCooldownSeconds,
  });

  final String inviteId;
  final String otherPartyName;
  final String otherPartyEmail;
  final String otherPartyEmailMasked;
  final String relationship;
  final DateTime expiresAt;
  final int resendCooldownSeconds;

  factory PendingInvite.fromJson(Map<String, dynamic> json) => PendingInvite(
    inviteId: json['inviteId'] as String,
    otherPartyName: json['otherPartyName'] as String,
    otherPartyEmail: json['otherPartyEmail'] as String,
    otherPartyEmailMasked: json['otherPartyEmailMasked'] as String,
    relationship: (json['relationship'] as String?) ?? 'Child',
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    resendCooldownSeconds:
        (json['resendCooldownSeconds'] as num?)?.toInt() ?? 0,
  );
}

class TopUpRequest {
  const TopUpRequest({
    required this.id,
    required this.linkId,
    required this.parentUserId,
    required this.childUserId,
    required this.childName,
    required this.parentName,
    required this.targetLabel,
    required this.requestedAmount,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.subBudgetId,
    this.responseNote,
    this.decidedAt,
  });

  final String id;
  final String linkId;
  final String parentUserId;
  final String childUserId;
  final String childName;
  final String parentName;
  final String? subBudgetId;
  final String targetLabel;
  final double requestedAmount;
  final String reason;
  final String status; // pending | approved | declined
  final String? responseNote;
  final DateTime? decidedAt;
  final DateTime createdAt;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';

  factory TopUpRequest.fromJson(Map<String, dynamic> json) => TopUpRequest(
    id: json['id'] as String,
    linkId: json['linkId'] as String,
    parentUserId: json['parentUserId'] as String,
    childUserId: json['childUserId'] as String,
    childName: (json['childName'] as String?) ?? 'Child',
    parentName: (json['parentName'] as String?) ?? 'Parent',
    subBudgetId: json['subBudgetId'] as String?,
    targetLabel: (json['targetLabel'] as String?) ?? 'Monthly Budget',
    requestedAmount: (json['requestedAmount'] as num).toDouble(),
    reason: (json['reason'] as String?) ?? '',
    status: (json['status'] as String?) ?? 'pending',
    responseNote: json['responseNote'] as String?,
    decidedAt: json['decidedAt'] != null
        ? DateTime.parse(json['decidedAt'] as String)
        : null,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class ParentalAlert {
  const ParentalAlert({
    required this.id,
    required this.alertType,
    required this.title,
    required this.message,
    required this.emailSent,
    required this.isRead,
    required this.createdAt,
    this.spentAmount,
    this.limitAmount,
    this.category,
  });

  final String id;
  final String alertType;
  final String title;
  final String message;
  final double? spentAmount;
  final double? limitAmount;
  final String? category;
  final bool emailSent;
  final bool isRead;
  final DateTime createdAt;

  bool get isOverspend =>
      alertType == 'overall_crossed' || alertType == 'sub_budget_crossed';

  bool get shouldPopup =>
      isOverspend ||
      alertType == 'topup_requested' ||
      alertType == 'split_match_detected' ||
      alertType == 'split_reminder';

  factory ParentalAlert.fromJson(Map<String, dynamic> json) => ParentalAlert(
    id: json['id'] as String,
    alertType: json['alertType'] as String,
    title: json['title'] as String,
    message: json['message'] as String,
    spentAmount: (json['spentAmount'] as num?)?.toDouble(),
    limitAmount: (json['limitAmount'] as num?)?.toDouble(),
    category: json['category'] as String?,
    emailSent: (json['emailSent'] as bool?) ?? false,
    isRead: (json['isRead'] as bool?) ?? false,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class ParentalOverview {
  const ParentalOverview({
    required this.month,
    required this.profile,
    required this.familySummary,
    required this.children,
    required this.pendingInvitesSent,
    required this.childSupervision,
    required this.pendingInvitesReceived,
    required this.unreadAlertsCount,
    this.topUpRequests = const [],
  });

  final String month;
  final ParentalProfile profile;
  final FamilySummary familySummary;
  final List<ChildNode> children;
  final List<PendingInvite> pendingInvitesSent;
  final ChildSupervision? childSupervision;
  final List<PendingInvite> pendingInvitesReceived;
  final List<TopUpRequest> topUpRequests;
  final int unreadAlertsCount;

  factory ParentalOverview.empty() => ParentalOverview(
    month: '',
    profile: ParentalProfile.empty(),
    familySummary: FamilySummary.empty(),
    children: const [],
    pendingInvitesSent: const [],
    childSupervision: null,
    pendingInvitesReceived: const [],
    topUpRequests: const [],
    unreadAlertsCount: 0,
  );

  factory ParentalOverview.fromJson(Map<String, dynamic> json) =>
      ParentalOverview(
        month: (json['month'] as String?) ?? '',
        profile: ParentalProfile.fromJson(
          json['profile'] as Map<String, dynamic>,
        ),
        familySummary: FamilySummary.fromJson(
          json['familySummary'] as Map<String, dynamic>,
        ),
        children: ((json['children'] as List<dynamic>?) ?? const [])
            .map((e) => ChildNode.fromJson(e as Map<String, dynamic>))
            .toList(),
        pendingInvitesSent:
            ((json['pendingInvitesSent'] as List<dynamic>?) ?? const [])
                .map((e) => PendingInvite.fromJson(e as Map<String, dynamic>))
                .toList(),
        childSupervision: json['childSupervision'] != null
            ? ChildSupervision.fromJson(
                json['childSupervision'] as Map<String, dynamic>,
              )
            : null,
        pendingInvitesReceived:
            ((json['pendingInvitesReceived'] as List<dynamic>?) ?? const [])
                .map((e) => PendingInvite.fromJson(e as Map<String, dynamic>))
                .toList(),
        topUpRequests: ((json['topUpRequests'] as List<dynamic>?) ?? const [])
            .map((e) => TopUpRequest.fromJson(e as Map<String, dynamic>))
            .toList(),
        unreadAlertsCount: (json['unreadAlertsCount'] as num?)?.toInt() ?? 0,
      );
}
