import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_notifier.dart';
import 'package:kharchaabook/features/dashboard/data/finance_remote_datasource.dart';
import 'package:kharchaabook/features/dashboard/data/native_payment_message_service.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';
import 'package:kharchaabook/features/parental/presentation/providers/parental_provider.dart';
import 'package:kharchaabook/features/splits/presentation/providers/split_provider.dart';

final nativePaymentMessageServiceProvider =
    Provider<NativePaymentMessageService>((ref) {
      final svc = NativePaymentMessageService();
      svc.startListening();
      ref.onDispose(svc.dispose);
      return svc;
    });

final financeRemoteDataSourceProvider = Provider<FinanceRemoteDataSource>((
  ref,
) {
  return FinanceRemoteDataSource(
    storage: ref.watch(secureSessionStorageProvider),
  );
});

class DashboardState {
  const DashboardState({
    required this.selectedMonth,
    required this.summary,
    this.allTransactions = const [],
    this.permissions = const MessageCapturePermissionStatus(),
    this.isLoading = true,
    this.isSyncingMessages = false,
    this.lastSyncBanner,
    this.errorMessage,
  });

  final String selectedMonth;
  final DashboardSummary summary;
  final List<FinanceTransaction> allTransactions;
  final MessageCapturePermissionStatus permissions;
  final bool isLoading;
  final bool isSyncingMessages;
  final String? lastSyncBanner;
  final String? errorMessage;

  DashboardState copyWith({
    String? selectedMonth,
    DashboardSummary? summary,
    List<FinanceTransaction>? allTransactions,
    MessageCapturePermissionStatus? permissions,
    bool? isLoading,
    bool? isSyncingMessages,
    String? lastSyncBanner,
    bool clearSyncBanner = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DashboardState(
      selectedMonth: selectedMonth ?? this.selectedMonth,
      summary: summary ?? this.summary,
      allTransactions: allTransactions ?? this.allTransactions,
      permissions: permissions ?? this.permissions,
      isLoading: isLoading ?? this.isLoading,
      isSyncingMessages: isSyncingMessages ?? this.isSyncingMessages,
      lastSyncBanner: clearSyncBanner
          ? null
          : (lastSyncBanner ?? this.lastSyncBanner),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class DashboardNotifier extends Notifier<DashboardState> {
  StreamSubscription<FinanceTransaction>? _liveSub;

  static String currentMonthKey() =>
      DateFormat('yyyy-MM').format(DateTime.now());

  @override
  DashboardState build() {
    final month = currentMonthKey();
    final msgService = ref.watch(nativePaymentMessageServiceProvider);
    _liveSub?.cancel();
    _liveSub = msgService.liveTransactions.listen(_handleLiveIncomingPayment);
    ref.onDispose(() => _liveSub?.cancel());

    // Reload whenever authenticated user changes
    final userId = ref.watch(authProvider.select((s) => s.user?.id));
    if (userId != null) {
      Future.microtask(initializeDashboard);
    }

    return DashboardState(
      selectedMonth: month,
      summary: DashboardSummary.empty(month),
      isLoading: userId != null,
    );
  }

  Future<void> initializeDashboard() async {
    await refreshPermissions();
    await loadDashboard();
    // Auto-sync SMS inbox silently on launch if SMS permission is already granted
    if (state.permissions.smsGranted) {
      await syncSmsMessages(silentIfZero: true);
    }
  }

  Future<void> refreshPermissions() async {
    final perms = await ref
        .read(nativePaymentMessageServiceProvider)
        .getPermissionStatus();
    state = state.copyWith(permissions: perms);
  }

  Future<void> loadDashboard({String? month}) async {
    final targetMonth = month ?? state.selectedMonth;
    state = state.copyWith(
      selectedMonth: targetMonth,
      isLoading: true,
      clearError: true,
    );

    try {
      final api = ref.read(financeRemoteDataSourceProvider);
      final summary = await api.fetchDashboard(month: targetMonth);
      final txs = await api.listTransactions(month: targetMonth);
      state = state.copyWith(
        summary: summary,
        allTransactions: txs,
        isLoading: false,
      );
      unawaited(
        ref.read(parentalProvider.notifier).loadOverview(month: targetMonth),
      );
      unawaited(ref.read(splitProvider.notifier).loadSplits());
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to load dashboard data. Pull down to retry.',
      );
    }
  }

  Future<bool> enableSmsAutoSync() async {
    final svc = ref.read(nativePaymentMessageServiceProvider);
    final granted = await svc.requestSmsPermission();
    await refreshPermissions();
    if (granted) {
      await syncSmsMessages(silentIfZero: false);
    }
    return granted;
  }

  Future<void> openNotificationAccessSettings() async {
    await ref
        .read(nativePaymentMessageServiceProvider)
        .openNotificationSettings();
  }

  Future<({int inserted, int skipped})> syncSmsMessages({
    bool silentIfZero = false,
  }) async {
    if (state.isSyncingMessages) return (inserted: 0, skipped: 0);
    state = state.copyWith(isSyncingMessages: true, clearError: true);

    try {
      final svc = ref.read(nativePaymentMessageServiceProvider);
      final parsed = await svc.scanRecentPaymentSms(days: 7);
      final result = await ref
          .read(financeRemoteDataSourceProvider)
          .syncBatch(parsed);
      await loadDashboard();

      final banner = result.inserted > 0
          ? 'Added ${result.inserted} online payment${result.inserted == 1 ? '' : 's'} from ${parsed.length} bank/UPI SMS!'
          : (silentIfZero
                ? null
                : (parsed.isEmpty
                      ? 'No bank debit/credit SMS found in inbox. Try enabling UPI App Notifications too.'
                      : 'Scanned ${parsed.length} bank/UPI SMS — all already synced.'));

      state = state.copyWith(
        isSyncingMessages: false,
        lastSyncBanner: banner,
        clearSyncBanner: banner == null,
      );
      return result;
    } catch (_) {
      state = state.copyWith(
        isSyncingMessages: false,
        errorMessage: 'Could not sync payment messages right now.',
      );
      return (inserted: 0, skipped: 0);
    }
  }

  Future<void> _handleLiveIncomingPayment(FinanceTransaction tx) async {
    final isAuthenticated = ref.read(authProvider).isAuthenticated;
    if (!isAuthenticated) return;

    try {
      final res = await ref
          .read(financeRemoteDataSourceProvider)
          .createTransaction(tx);
      if (res.created) {
        await loadDashboard();
        state = state.copyWith(
          lastSyncBanner:
              'Auto-added ${tx.merchant} (${tx.isCredit ? '+' : '-'}₹${tx.amount.toStringAsFixed(0)})',
        );
      }
    } catch (_) {
      // Ignore transient live sync errors silently
    }
  }

  Future<({bool ok, String? transactionId})> saveTransaction(
    FinanceTransaction tx, {
    bool isEdit = false,
  }) async {
    try {
      final api = ref.read(financeRemoteDataSourceProvider);
      String? createdId = tx.id.isNotEmpty ? tx.id : null;
      if (isEdit) {
        await api.updateTransaction(tx);
      } else {
        final res = await api.createTransaction(tx);
        createdId = res.id;
      }
      await loadDashboard();
      return (ok: true, transactionId: createdId);
    } catch (_) {
      state = state.copyWith(errorMessage: 'Could not save transaction.');
      return (ok: false, transactionId: null);
    }
  }

  Future<void> deleteTransaction(String id) async {
    try {
      await ref.read(financeRemoteDataSourceProvider).deleteTransaction(id);
      await loadDashboard();
    } catch (_) {
      state = state.copyWith(errorMessage: 'Could not delete transaction.');
    }
  }

  Future<bool> updateMonthlyBudget(double budget) async {
    try {
      await ref.read(financeRemoteDataSourceProvider).updateBudget(budget);
      await loadDashboard();
      return true;
    } catch (_) {
      state = state.copyWith(errorMessage: 'Could not update budget.');
      return false;
    }
  }

  void dismissSyncBanner() {
    state = state.copyWith(clearSyncBanner: true);
  }
}

final dashboardProvider = NotifierProvider<DashboardNotifier, DashboardState>(
  DashboardNotifier.new,
);
