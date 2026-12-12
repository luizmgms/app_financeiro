import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../constants/app_constants.dart';

/// Serviço de persistência local e cache com Hive.
class LocalStorageService {
  Box<dynamic>? _settingsBox;
  final Map<String, dynamic> _memoryFallback = <String, dynamic>{};
  bool _initialized = false;

  static const String _bankDraftsKey = 'bank_notification_drafts_v1';
  static const String _processedBankFingerprintsKey =
      'bank_notification_processed_fps_v1';

  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Hive.initFlutter();
      _settingsBox = await Hive.openBox<dynamic>(AppConstants.settingsBoxName);
      _initialized = true;
    } catch (_) {
      // Em testes unitários ou ambientes restritos, permite seguir sem falhar.
      _initialized = false;
    }
  }

  ThemeMode loadThemeMode() {
    final stored = _settingsBox?.get(AppConstants.themeModeKey) as String?;
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    await _settingsBox?.put(AppConstants.themeModeKey, mode.name);
  }

  String loadLocaleCode() {
    return (_settingsBox?.get(AppConstants.localeCodeKey) as String?) ??
        AppConstants.defaultLocale;
  }

  Future<void> saveLocaleCode(String localeCode) async {
    await _settingsBox?.put(AppConstants.localeCodeKey, localeCode);
  }

  String? loadBankDraftsJson() {
    if (_settingsBox != null) {
      return _settingsBox!.get(_bankDraftsKey) as String?;
    }
    return _memoryFallback[_bankDraftsKey] as String?;
  }

  Future<void> saveBankDraftsJson(String rawJson) async {
    _memoryFallback[_bankDraftsKey] = rawJson;
    await _settingsBox?.put(_bankDraftsKey, rawJson);
  }

  List<String> loadProcessedBankFingerprints() {
    final raw = _settingsBox != null
        ? _settingsBox!.get(_processedBankFingerprintsKey)
        : _memoryFallback[_processedBankFingerprintsKey];
    if (raw is List) {
      return raw.map((item) => item.toString()).toList(growable: false);
    }
    return const <String>[];
  }

  Future<void> saveProcessedBankFingerprints(List<String> fingerprints) async {
    final trimmed = fingerprints.length > 250
        ? fingerprints.sublist(fingerprints.length - 250)
        : fingerprints;
    _memoryFallback[_processedBankFingerprintsKey] = trimmed;
    await _settingsBox?.put(_processedBankFingerprintsKey, trimmed);
  }
}
