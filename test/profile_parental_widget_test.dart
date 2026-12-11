import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharchaabook/core/design_system/app_theme.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';
import 'package:kharchaabook/features/dashboard/data/native_payment_message_service.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/dashboard/presentation/tabs/profile_tab.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';

class _FakeAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => AuthState(
    status: AuthStatus.authenticated,
    user: AuthUser(
      id: 'parent-1',
      fullName: 'Sneha Patil',
      email: 'parent@example.com',
      emailVerified: true,
      accountStatus: 'active',
      termsAcceptedAt: DateTime(2026, 12, 1),
      privacyAcceptedAt: DateTime(2026, 12, 1),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
  );
}

class _FakeDashboardNotifier extends DashboardNotifier {
  @override
  DashboardState build() => DashboardState(
    selectedMonth: '2026-12',
    summary: DashboardSummary.empty('2026-12'),
    allTransactions: const [],
    permissions: const MessageCapturePermissionStatus(smsGranted: true),
    isLoading: false,
  );
}

class _FakeParentalNotifier extends ParentalNotifier {
  _FakeParentalNotifier(this._initial);
  final ParentalState _initial;

  @override
  ParentalState build() => _initial;

  @override
  Future<void> loadOverview({String? month}) async {}

  @override
  Future<void> pollAlertsForPopup() async {}
}

void main() {
  testWidgets(
    'Parent Profile displays multi-child Name, Budget & Expense cards and opens Category-Wise Data sheet on tap without overflow on 360x740',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final child1 = ChildNode(
        linkId: 'link-1',
        childUserId: 'child-1',
        childName: 'Aarav Patil',
        childEmail: 'aarav@example.com',
        relationship: 'Son',
        verifiedAt: DateTime(2026, 12, 5),
        monthlyBudget: 8000,
        totalSpent: 6100,
        remainingBudget: 1900,
        usedPercent: 76,
        isOverallCrossed: false,
        alertInApp: true,
        alertEmail: true,
        totalSubAllocated: 8000,
        unallocatedBudget: 0,
        subBudgets: const [
          SubBudgetProgress(
            id: 'sb-1',
            name: 'Food & Canteen',
            category: 'Food & Dining',
            limitAmount: 3000,
            spentAmount: 2400,
            remainingAmount: 600,
            usedPercent: 80,
            isCrossed: false,
          ),
          SubBudgetProgress(
            id: 'sb-2',
            name: 'Shopping',
            category: 'Shopping',
            limitAmount: 1500,
            spentAmount: 1650,
            remainingAmount: 0,
            usedPercent: 110,
            isCrossed: true,
          ),
        ],
        categoryBreakdown: const [
          CategorySpendSummary(
            category: 'Food & Dining',
            amount: 2400,
            percentage: 39,
            transactionCount: 5,
          ),
          CategorySpendSummary(
            category: 'Shopping',
            amount: 1650,
            percentage: 27,
            transactionCount: 2,
          ),
        ],
      );

      final child2 = ChildNode(
        linkId: 'link-2',
        childUserId: 'child-2',
        childName: 'Ananya Patil',
        childEmail: 'ananya@gmail.com',
        relationship: 'Daughter',
        verifiedAt: DateTime(2026, 12, 6),
        monthlyBudget: 5000,
        totalSpent: 2000,
        remainingBudget: 3000,
        usedPercent: 40,
        isOverallCrossed: false,
        alertInApp: true,
        alertEmail: true,
        totalSubAllocated: 3000,
        unallocatedBudget: 2000,
        subBudgets: const [],
        categoryBreakdown: const [
          CategorySpendSummary(
            category: 'Education',
            amount: 2000,
            percentage: 100,
            transactionCount: 2,
          ),
        ],
      );

      final fakeState = ParentalState(
        overview: ParentalOverview(
          month: '2026-12',
          profile: const ParentalProfile(
            enabled: true,
            role: 'parent',
            familyName: 'Patil Family',
            inAppAlertsEnabled: true,
            emailAlertsEnabled: true,
          ),
          familySummary: const FamilySummary(
            totalAllocatedBudget: 13000,
            totalSpent: 8100,
            remainingBudget: 4900,
            usedPercent: 62,
            totalMembers: 2,
            overspentMembersCount: 1,
          ),
          children: [child1, child2],
          pendingInvitesSent: const [],
          childSupervision: null,
          pendingInvitesReceived: const [],
          unreadAlertsCount: 2,
        ),
        alerts: const [],
        selectedChildLinkId: 'link-1',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_FakeAuthNotifier.new),
            dashboardProvider.overrideWith(_FakeDashboardNotifier.new),
            parentalProvider.overrideWith(
              () => _FakeParentalNotifier(fakeState),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ProfileTab(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Displays Name, Budget, Expense for multiple children
      expect(find.text('Sneha Patil'), findsOneWidget);
      expect(find.text('Aarav Patil'), findsOneWidget);
      expect(find.text('Budget'), findsAtLeastNWidgets(1));
      expect(find.text('Expense'), findsAtLeastNWidgets(1));
      expect(find.text('Category Data'), findsAtLeastNWidgets(1));

      // Tapping Category Data opens Category-Wise sheet ONLY
      await tester.tap(find.text('Category Data').first);
      await tester.pumpAndSettle();
      expect(find.text('Category-Wise Expenses'), findsOneWidget);
      expect(find.text('Category totals only'), findsOneWidget);
      expect(find.text('Food & Canteen'), findsOneWidget);
    },
  );

  testWidgets(
    'Linked Child view hides Leave/Remove button and locks Parental Control switch',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final childState = ParentalState(
        overview: ParentalOverview(
          month: '2026-12',
          profile: const ParentalProfile(
            enabled: true,
            role: 'child',
            familyName: 'My Family',
            inAppAlertsEnabled: true,
            emailAlertsEnabled: true,
          ),
          familySummary: FamilySummary.empty(),
          children: const [],
          pendingInvitesSent: const [],
          childSupervision: ChildSupervision(
            linkId: 'link-1',
            parentUserId: 'parent-1',
            parentName: 'Sneha Patil',
            parentEmail: 'parent@example.com',
            relationship: 'Son',
            verifiedAt: DateTime(2026, 12, 5),
            monthlyBudget: 8000,
            totalSpent: 2000,
            remainingBudget: 6000,
            usedPercent: 25,
            isOverallCrossed: false,
            alertInApp: true,
            alertEmail: true,
            totalSubAllocated: 3000,
            unallocatedBudget: 5000,
            subBudgets: const [],
          ),
          pendingInvitesReceived: const [],
          unreadAlertsCount: 0,
        ),
        alerts: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_FakeAuthNotifier.new),
            dashboardProvider.overrideWith(_FakeDashboardNotifier.new),
            parentalProvider.overrideWith(
              () => _FakeParentalNotifier(childState),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ProfileTab(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Supervised by Sneha Patil'), findsOneWidget);
      expect(find.text('Leave'), findsNothing);
      expect(find.byType(Switch), findsNothing); // Locked switch!
    },
  );
}
