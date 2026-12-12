import 'dart:async';
import 'package:flutter/services.dart';
import '../utils/platform_info.dart';

/// Ações rápidas expostas via App Shortcuts e Widget nativo na tela inicial do Android.
enum AppQuickAction {
  newExpense('new_expense'),
  aiChat('ai_chat'),
  sendReceipt('send_receipt'),
  reviewBankDrafts('review_bank_drafts');

  const AppQuickAction(this.wireValue);

  final String wireValue;

  static AppQuickAction? fromWire(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    for (final value in values) {
      if (value.wireValue == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// Ponte com `MainActivity.kt` para receber atalhos rápidos do ícone ou do Widget Android.
class AppQuickActionService {
  AppQuickActionService({
    MethodChannel? channel,
    bool? isSupportedOverride,
  })  : _channel = channel ??
            const MethodChannel(
              'br.com.financecontrol.finance_control/quick_actions',
            ),
        _isSupportedOverride = isSupportedOverride;

  final MethodChannel _channel;
  final bool? _isSupportedOverride;
  final StreamController<AppQuickAction> _streamController =
      StreamController<AppQuickAction>.broadcast();
  bool _initialized = false;

  bool get isSupported => _isSupportedOverride ?? PlatformInfo.isAndroid;

  Stream<AppQuickAction> get quickActionsStream => _streamController.stream;

  void initialize() {
    if (_initialized || !isSupported) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onQuickAction') {
        final action = AppQuickAction.fromWire(call.arguments?.toString());
        if (action != null && !_streamController.isClosed) {
          _streamController.add(action);
        }
      }
    });
  }

  Future<AppQuickAction?> consumeInitialQuickAction() async {
    if (!isSupported) return null;
    initialize();
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'consumeInitialQuickAction',
      );
      return AppQuickAction.fromWire(raw?.toString());
    } catch (_) {
      // Falha silenciosa em ambientes sem handler nativo (ex.: testes).
      return null;
    }
  }

  void dispose() {
    if (_initialized) {
      _channel.setMethodCallHandler(null);
      _initialized = false;
    }
    _streamController.close();
  }
}
