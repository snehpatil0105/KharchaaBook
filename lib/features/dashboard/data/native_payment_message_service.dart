import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kharchaabook/features/dashboard/data/payment_message_parser.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';

class MessageCapturePermissionStatus {
  const MessageCapturePermissionStatus({
    this.smsGranted = false,
    this.notificationAccessGranted = false,
  });

  final bool smsGranted;
  final bool notificationAccessGranted;

  bool get isAnyAutoSyncActive => smsGranted || notificationAccessGranted;
}

/// Bridges native Android SMS Inbox scanning, live incoming SMS broadcast, and
/// UPI NotificationListenerService into Flutter.
class NativePaymentMessageService {
  static const MethodChannel _method = MethodChannel(
    'com.kharchaabook.app/payment_messages',
  );
  static const EventChannel _events = EventChannel(
    'com.kharchaabook.app/live_payment_stream',
  );

  final StreamController<FinanceTransaction> _liveController =
      StreamController<FinanceTransaction>.broadcast();
  StreamSubscription<dynamic>? _nativeSub;

  Stream<FinanceTransaction> get liveTransactions => _liveController.stream;

  void startListening() {
    if (_nativeSub != null) return;
    try {
      _nativeSub = _events.receiveBroadcastStream().listen((dynamic raw) {
        if (raw is Map) {
          final parsed = _parseRawPayload(raw);
          if (parsed != null) {
            _liveController.add(parsed);
          }
        }
      }, onError: (_) {});
    } catch (_) {
      // Safe no-op on non-Android platforms / unit tests
    }
  }

  Future<MessageCapturePermissionStatus> getPermissionStatus() async {
    try {
      final res = await _method.invokeMapMethod<String, dynamic>(
        'getPermissionStatus',
      );
      return MessageCapturePermissionStatus(
        smsGranted: (res?['smsGranted'] as bool?) ?? false,
        notificationAccessGranted:
            (res?['notificationAccessGranted'] as bool?) ?? false,
      );
    } catch (_) {
      return const MessageCapturePermissionStatus();
    }
  }

  Future<bool> requestSmsPermission() async {
    try {
      final granted = await _method.invokeMethod<bool>('requestSmsPermission');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    try {
      final ok = await _method.invokeMethod<bool>('openNotificationSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPostNotificationPermission() async {
    try {
      final granted = await _method.invokeMethod<bool>(
        'requestPostNotificationPermission',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> showBudgetAlertNotification({
    required String title,
    required String body,
    required int id,
  }) async {
    try {
      await _method.invokeMethod<bool>('showBudgetAlertNotification', {
        'title': title,
        'body': body,
        'id': id,
      });
    } catch (_) {
      // Safe no-op on non-Android platforms / unit tests
    }
  }

  /// Scans recent bank/UPI payment SMS messages from the phone inbox, parses
  /// them through [PaymentMessageParser], and returns structured transactions.
  Future<List<FinanceTransaction>> scanRecentPaymentSms({int days = 7}) async {
    try {
      final rawList = await _method.invokeListMethod<dynamic>(
        'scanRecentPaymentSms',
        {'days': days},
      );
      if (rawList == null) return const [];
      final parsedList = <FinanceTransaction>[];
      for (final item in rawList) {
        if (item is Map) {
          final tx = _parseRawPayload(item);
          if (tx != null) parsedList.add(tx);
        }
      }
      return parsedList;
    } catch (_) {
      return const [];
    }
  }

  FinanceTransaction? _parseRawPayload(Map<dynamic, dynamic> map) {
    final captureMethod = (map['captureMethod'] ?? 'sms_auto').toString();
    final sender = (map['sender'] ?? '').toString();
    final title = (map['title'] ?? sender).toString();
    final body = (map['body'] ?? '').toString();
    final tsMs = map['timestamp'] is int
        ? map['timestamp'] as int
        : DateTime.now().millisecondsSinceEpoch;

    return PaymentMessageParser.parse(
      captureMethod: captureMethod,
      sender: sender,
      title: title,
      body: body,
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
    );
  }

  void dispose() {
    _nativeSub?.cancel();
    _liveController.close();
  }
}
