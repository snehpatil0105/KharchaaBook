import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';
import 'package:kharchaabook/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/splits/data/split_remote_datasource.dart';
import 'package:kharchaabook/features/splits/domain/split_models.dart';

final splitRemoteDataSourceProvider = Provider<SplitRemoteDataSource>((ref) {
  return SplitRemoteDataSource(
    storage: ref.watch(secureSessionStorageProvider),
  );
});

class SplitState {
  const SplitState({
    required this.summary,
    this.isLoading = false,
    this.isBusy = false,
    this.errorMessage,
    this.successMessage,
  });

  final SplitSummary summary;
  final bool isLoading;
  final bool isBusy;
  final String? errorMessage;
  final String? successMessage;

  SplitState copyWith({
    SplitSummary? summary,
    bool? isLoading,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    String? successMessage,
    bool clearSuccess = false,
  }) {
    return SplitState(
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess
          ? null
          : (successMessage ?? this.successMessage),
    );
  }
}

class SplitNotifier extends Notifier<SplitState> {
  @override
  SplitState build() {
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    final status = ref.watch(authProvider.select((s) => s.status));
    if (status == AuthStatus.authenticated && userId != null) {
      Future.microtask(loadSplits);
    }
    return SplitState(summary: SplitSummary.empty());
  }

  SplitRemoteDataSource get _api => ref.read(splitRemoteDataSourceProvider);

  Future<void> loadSplits() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final summary = await _api.fetchSplits();
      state = state.copyWith(summary: summary, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<bool> createSplitBill({
    String? transactionId,
    required String title,
    required double totalAmount,
    required String category,
    required List<SplitParticipantDraft> participants,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearSuccess: true);
    try {
      await _api.createSplitBill(
        transactionId: transactionId,
        title: title,
        totalAmount: totalAmount,
        category: category,
        participants: participants,
      );
      await loadSplits();
      state = state.copyWith(
        isBusy: false,
        successMessage: 'Split bill saved! Auto-matching incoming payments.',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> confirmSettlement(String participantId) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.confirmSettlement(participantId);
      await loadSplits();
      unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      unawaited(ref.read(parentalProvider.notifier).loadOverview());
      state = state.copyWith(
        isBusy: false,
        successMessage: 'Payment confirmed ✓ • Reduced from your total spent',
      );
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<void> dismissMatch(String participantId) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.dismissMatch(participantId);
      await loadSplits();
      state = state.copyWith(isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<void> settleCash(String participantId) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.settleCash(participantId);
      await loadSplits();
      unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      unawaited(ref.read(parentalProvider.notifier).loadOverview());
      state = state.copyWith(
        isBusy: false,
        successMessage: 'Marked paid in Cash ✓ • Reduced from your total spent',
      );
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  Future<List<SplitCreditCandidate>> fetchCandidateCredits(
    String participantId,
  ) {
    return _api.fetchCandidateCredits(participantId);
  }

  Future<bool> settleOnline(
    String participantId, {
    String? transactionId,
    String? senderNote,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.settleOnline(
        participantId,
        transactionId: transactionId,
        senderNote: senderNote,
      );
      await loadSplits();
      unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      unawaited(ref.read(parentalProvider.notifier).loadOverview());
      state = state.copyWith(
        isBusy: false,
        successMessage: transactionId != null
            ? 'Online payment tagged & settled ✓ • Reduced from total spent'
            : 'Marked paid Online ✓ • Reduced from total spent',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> deleteSplitBill(String billId) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _api.deleteSplitBill(billId);
      await loadSplits();
      unawaited(ref.read(dashboardProvider.notifier).loadDashboard());
      unawaited(ref.read(parentalProvider.notifier).loadOverview());
      state = state.copyWith(isBusy: false);
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }
}

final splitProvider = NotifierProvider<SplitNotifier, SplitState>(
  SplitNotifier.new,
);
