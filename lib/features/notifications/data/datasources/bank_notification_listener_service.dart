import 'dart:async';
import 'package:flutter/services.dart';
import '../../../../core/utils/platform_info.dart';
import '../../domain/services/bank_notification_parser.dart';

class BankListenerStatus {
  const BankListenerStatus({
    this.hasPermission = false,
    this.captureEnabled = true,
    this.notifyOnCapture = true,
    this.queuedCount = 0,
  });

  factory BankListenerStatus.fromMap(Map<Object?, Object?> raw) {
    return BankListenerStatus(
      hasPermission: raw['hasPermission'] == true,
      captureEnabled: raw['captureEnabled'] != false,
      notifyOnCapture: raw['notifyOnCapture'] != false,
      queuedCount: (raw['queuedCount'] as num?)?.toInt() ?? 0,
    );
  }

  final bool hasPermission;
  final bool captureEnabled;
  final bool notifyOnCapture;
  final int queuedCount;
}

/// Ponte com `MainActivity.kt` e `BankNotificationListenerService` para ler
/// notificações bancárias capturadas localmente no Android.
class BankNotificationListenerService {
  BankNotificationListenerService({
    MethodChannel? channel,
    bool? isSupportedOverride,
  })  : _channel = channel ??
            const MethodChannel(
              'br.com.financecontrol.finance_control/bank_notifications',
            ),
        _isSupportedOverride = isSupportedOverride;

  final MethodChannel _channel;
  final bool? _isSupportedOverride;
  final StreamController<void> _updatesController =
      StreamController<void>.broadcast();
  bool _initialized = false;

  bool get isSupported => _isSupportedOverride ?? PlatformInfo.isAndroid;

  Stream<void> get updatesStream => _updatesController.stream;

  void initialize() {
    if (_initialized || !isSupported) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPendingDraftsAvailable' &&
          !_updatesController.isClosed) {
        _updatesController.add(null);
      }
    });
  }

  Future<BankListenerStatus> getStatus() async {
    if (!isSupported) return const BankListenerStatus();
    initialize();
    try {
      final raw = await _channel.invokeMethod<dynamic>('getStatus');
      if (raw is Map) {
        return BankListenerStatus.fromMap(raw);
      }
    } catch (_) {
      // Silencioso em ambientes sem canal nativo (ex.: testes).
    }
    return const BankListenerStatus();
  }

  Future<List<RawCapturedNotification>>
      consumePendingCapturedNotifications() async {
    if (!isSupported) return const <RawCapturedNotification>[];
    initialize();
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'consumePendingCapturedNotifications',
      );
      if (raw is List) {
        return raw
            .whereType<Map<Object?, Object?>>()
            .map(RawCapturedNotification.fromMap)
            .toList(growable: false);
      }
    } catch (_) {
      // Silencioso em ambientes sem canal nativo.
    }
    return const <RawCapturedNotification>[];
  }

  Future<bool> setCaptureEnabled(bool enabled) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setCaptureEnabled',
        {'enabled': enabled},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setNotifyOnCaptureEnabled(bool enabled) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setNotifyOnCaptureEnabled',
        {'enabled': enabled},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openNotificationListenerSettings() async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'openNotificationListenerSettings',
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelDraftNotification() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<dynamic>('cancelDraftNotification');
    } catch (_) {
      // Ignora em ambientes sem canal nativo.
    }
  }

  void dispose() {
    if (_initialized) {
      _channel.setMethodCallHandler(null);
      _initialized = false;
    }
    _updatesController.close();
  }
}
