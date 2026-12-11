import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/parental/data/parental_remote_datasource.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';

final parentalRemoteDataSourceProvider = Provider<ParentalRemoteDataSource>((
  ref,
) {
  return ParentalRemoteDataSource(
    storage: ref.watch(secureSessionStorageProvider),
  );
});

class ParentalState {
  const ParentalState({
    required this.overview,
    required this.alerts,
    this.selectedChildLinkId,
    this.pendingPopupAlert,
    this.isLoading = false,
    this.isBusy = false,
    this.errorMessage,
    this.successMessage,
  });

  final ParentalOverview overview;
  final List<ParentalAlert> alerts;
  final String? selectedChildLinkId;
  final ParentalAlert? pendingPopupAlert;
  final bool isLoading;
  final bool isBusy;
  final String? errorMessage;
  final String? successMessage;

  ChildNode? get selectedChild {
    if (overview.children.isEmpty) return null;
    if (selectedChildLinkId != null) {
      for (final child in overview.children) {
        if (child.linkId == selectedChildLinkId) return child;
      }
    }
    return overview.children.first;
  }

  ParentalState copyWith({
    ParentalOverview? overview,
    List<ParentalAlert>? alerts,
    String? selectedChildLinkId,
    ParentalAlert? pendingPopupAlert,
    bool clearPopupAlert = false,
    bool? isLoading,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    String? successMessage,
    bool clearSuccess = false,
  }) {
    return ParentalState(
      overview: overview ?? this.overview,
      alerts: alerts ?? this.alerts,
      selectedChildLinkId: selectedChildLinkId ?? this.selectedChildLinkId,
      pendingPopupAlert: clearPopupAlert
          ? null
          : (pendingPopupAlert ?? this.pendingPopupAlert),
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess
          ? null
          : (successMessage ?? this.successMessage),
    );
  }
}

class ParentalNotifier extends Notifier<ParentalState> {
  final Set<String> _announcedAlertIds = {};

  @override
  ParentalState build() {
    _announcedAlertIds.clear();

    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    final status = ref.watch(authProvider.select((s) => s.status));
    if (status == AuthStatus.authenticated && userId != null) {
      Future.microtask(() async {
        await loadOverview();
        await pollAlertsForPopup();
      });
    }
    return ParentalState(
      overview: ParentalOverview.empty(),
      alerts: const [],
    );
  }

  ParentalRemoteDataSource get _api =>
      ref.read(parentalRemoteDataSourceProvider);

  Future<void> loadOverview({String? month}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final wasSupervisedChild = state.overview.childSupervision != null;
      final overview = await _api.fetchOverview(month: month);
      String? nextSelected = state.selectedChildLinkId;
      if (overview.children.isEmpty) {
        nextSelected = null;
      } else if (nextSelected == null ||
          !overview.children.any((c) => c.linkId == nextSelected)) {
        nextSelected = overview.children.first.linkId;
      }
      state = state.copyWith(
        overview: overview,
        selectedChildLinkId: nextSelected,
        isLoading: false,
      );
      if (wasSupervisedChild && overview.childSupervision == null) {
        unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      }
      if (overview.unreadAlertsCount > 0) {
        unawaited(pollAlertsForPopup());
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  /// Checks for new unread overspend alerts, fires native Android heads-up
  /// push notifications, and surfaces an immediate on-screen pop-up banner.
  Future<void> pollAlertsForPopup() async {
    try {
      final alerts = await _api.fetchAlerts();
      final unreadCount = alerts.where((a) => !a.isRead).length;
      ParentalAlert? nextPopup;
      var shouldRefreshSupervision = false;
      var shouldRefreshSplits = false;

      for (final alert in alerts) {
        if (!alert.isRead && !_announcedAlertIds.contains(alert.id)) {
          if (alert.alertType == 'link_released' ||
              alert.alertType == 'link_verified' ||
              alert.alertType == 'topup_approved' ||
              alert.alertType == 'topup_declined') {
            _announcedAlertIds.add(alert.id);
            shouldRefreshSupervision = true;
          } else if (alert.shouldPopup) {
            _announcedAlertIds.add(alert.id);
            nextPopup ??= alert;
            if (alert.alertType == 'topup_requested') {
              shouldRefreshSupervision = true;
            }
            if (alert.alertType == 'split_match_detected' ||
                alert.alertType == 'split_reminder') {
              shouldRefreshSplits = true;
            }
            unawaited(
              ref
                  .read(nativePaymentMessageServiceProvider)
                  .showBudgetAlertNotification(
                    title: alert.title,
                    body: alert.message,
                    id: alert.id.hashCode & 0x7fffffff,
                  ),
            );
          }
        }
      }

      if (shouldRefreshSupervision) {
        unawaited(loadOverview());
        unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      }
      if (shouldRefreshSplits) {
        unawaited(ref.read(splitProvider.notifier).loadSplits());
      }

      final updatedOverview = ParentalOverview(
        month: state.overview.month,
        profile: state.overview.profile,
        familySummary: state.overview.familySummary,
        children: state.overview.children,
        pendingInvitesSent: state.overview.pendingInvitesSent,
        childSupervision: state.overview.childSupervision,
        pendingInvitesReceived: state.overview.pendingInvitesReceived,
        topUpRequests: state.overview.topUpRequests,
        unreadAlertsCount: unreadCount,
      );

      state = state.copyWith(
        overview: updatedOverview,
        alerts: alerts,
        pendingPopupAlert: nextPopup ?? state.pendingPopupAlert,
      );
    } catch (_) {
      // Silent background poll failure
    }
  }

  Future<void> dismissPopupAlert({bool markRead = true}) async {
    final alert = state.pendingPopupAlert;
    state = state.copyWith(clearPopupAlert: true);
    if (markRead && alert != null) {
      try {
        await _api.markAlertsRead(alertId: alert.id);
        await loadAlerts();
        await loadOverview();
      } catch (_) {}
    }
  }

  void selectChild(String linkId) {
    state = state.copyWith(selectedChildLinkId: linkId);
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }

  Future<void> toggleParentalEnabled(bool enabled) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      final role = enabled && state.overview.profile.role == 'none'
          ? 'parent'
          : state.overview.profile.role;
      await _api.updateSettings(enabled: enabled, role: role);
      await loadOverview();
      state = state.copyWith(
        isBusy: false,
        successMessage: enabled
            ? 'Parental Control enabled. Choose Parent or Child below.'
            : 'Parental Control turned off. Linked children have been released and can set their own budgets.',
      );
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<void> selectRole(String role) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.updateSettings(enabled: true, role: role);
      await loadOverview();
      state = state.copyWith(isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<void> updateFamilyPreferences({
    String? familyName,
    bool? inAppAlertsEnabled,
    bool? emailAlertsEnabled,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.updateSettings(
        familyName: familyName,
        inAppAlertsEnabled: inAppAlertsEnabled,
        emailAlertsEnabled: emailAlertsEnabled,
      );
      await loadOverview();
      state = state.copyWith(isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<
    ({
      String inviteId,
      String childName,
      String childEmailMasked,
      String relationship,
      int expiresInSeconds,
      int resendCooldownSeconds,
    })?
  >
  requestChildOtp({
    required String childEmail,
    required String relationship,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      final result = await _api.requestChildLinkOtp(
        childEmail: childEmail,
        relationship: relationship,
      );
      await loadOverview();
      state = state.copyWith(isBusy: false);
      return result;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return null;
    }
  }

  Future<bool> verifyChildOtp({
    required String inviteId,
    required String otp,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      final res = await _api.verifyChildLinkOtp(inviteId: inviteId, otp: otp);
      await loadOverview();
      state = state.copyWith(
        isBusy: false,
        selectedChildLinkId: res.linkId,
        successMessage:
            '${res.childName} verified via OTP and added to your family!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> cancelInvite(String inviteId) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.cancelInvite(inviteId);
      await loadOverview();
      state = state.copyWith(isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<bool> saveChildBudgetAndSplits({
    required String linkId,
    required double monthlyBudget,
    String? relationship,
    bool? alertInApp,
    bool? alertEmail,
    required List<SubBudgetDraft> subBudgets,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.updateChildBudgetAndSplits(
        linkId: linkId,
        monthlyBudget: monthlyBudget,
        relationship: relationship,
        alertInApp: alertInApp,
        alertEmail: alertEmail,
        subBudgets: subBudgets,
      );
      await loadOverview();
      await pollAlertsForPopup();
      state = state.copyWith(
        isBusy: false,
        successMessage: 'Child budget & divided sub-budgets saved!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> addLockedExpenseForChild({
    required String linkId,
    required double amount,
    required String category,
    required String merchant,
    String? note,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.addLockedExpenseForChild(
        linkId: linkId,
        amount: amount,
        category: category,
        merchant: merchant,
        note: note,
      );
      await loadOverview();
      await pollAlertsForPopup();
      state = state.copyWith(
        isBusy: false,
        successMessage:
            'Expense saved to child’s dashboard (locked from child editing).',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> unlinkMember(String linkId) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.unlinkMember(linkId);
      await loadOverview();
      state = state.copyWith(
        isBusy: false,
        successMessage: 'Child removed from family supervision.',
      );
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<bool> requestTopUp({
    String? subBudgetId,
    required double requestedAmount,
    required String reason,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.createTopUpRequest(
        subBudgetId: subBudgetId,
        requestedAmount: requestedAmount,
        reason: reason,
      );
      await loadOverview();
      state = state.copyWith(
        isBusy: false,
        successMessage:
            'Top-up request sent to your Parent Admin (app & Gmail alert)!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> decideTopUp({
    required String requestId,
    required String decision,
    String? responseNote,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.decideTopUpRequest(
        requestId: requestId,
        decision: decision,
        responseNote: responseNote,
      );
      await loadOverview();
      state = state.copyWith(
        isBusy: false,
        successMessage: decision == 'approved'
            ? 'Top-up approved & child budget updated automatically!'
            : 'Top-up request declined.',
      );
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<void> loadAlerts() async {
    try {
      final alerts = await _api.fetchAlerts();
      state = state.copyWith(alerts: alerts);
    } catch (_) {
      // Keep previous list if offline
    }
  }

  Future<void> markAllAlertsRead() async {
    try {
      await _api.markAlertsRead();
      await loadAlerts();
      await loadOverview();
    } catch (_) {
      // Non-fatal
    }
  }

  Future<void> deleteAlert(String alertId) async {
    final previous = state.alerts;
    final remaining = previous.where((a) => a.id != alertId).toList();
    final unreadCount = remaining.where((a) => !a.isRead).length;
    state = state.copyWith(
      alerts: remaining,
      overview: ParentalOverview(
        month: state.overview.month,
        profile: state.overview.profile,
        familySummary: state.overview.familySummary,
        children: state.overview.children,
        pendingInvitesSent: state.overview.pendingInvitesSent,
        childSupervision: state.overview.childSupervision,
        pendingInvitesReceived: state.overview.pendingInvitesReceived,
        topUpRequests: state.overview.topUpRequests,
        unreadAlertsCount: unreadCount,
      ),
    );
    try {
      await _api.deleteAlert(alertId);
    } catch (_) {
      await loadAlerts();
      await loadOverview();
    }
  }

  Future<void> clearAllAlerts() async {
    state = state.copyWith(
      alerts: const [],
      overview: ParentalOverview(
        month: state.overview.month,
        profile: state.overview.profile,
        familySummary: state.overview.familySummary,
        children: state.overview.children,
        pendingInvitesSent: state.overview.pendingInvitesSent,
        childSupervision: state.overview.childSupervision,
        pendingInvitesReceived: state.overview.pendingInvitesReceived,
        topUpRequests: state.overview.topUpRequests,
        unreadAlertsCount: 0,
      ),
    );
    try {
      await _api.deleteAllAlerts();
    } catch (_) {
      await loadAlerts();
      await loadOverview();
    }
  }
}

final parentalProvider = NotifierProvider<ParentalNotifier, ParentalState>(
  ParentalNotifier.new,
);
