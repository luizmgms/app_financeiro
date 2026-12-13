import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import '../../features/ai_assistant/data/datasources/media_input_service.dart';
import '../utils/platform_info.dart';
import 'web_share_target_bridge.dart';

/// Payload de comprovante (imagem ou PDF) recebido via menu Compartilhar do Android
/// ou via Web PWA Share Target.
class SharedReceiptPayload extends Equatable {
  const SharedReceiptPayload({
    this.bytes,
    this.mimeType,
    this.fileName,
    this.errorMessage,
  });

  /// Limite máximo aceito para compartilhamento de imagem/PDF pela IA (4,5 MB).
  static const int maxSharedReceiptBytes =
      ImagePickerMediaInputService.maxReceiptBytes;

  factory SharedReceiptPayload.fromMap(Map<Object?, Object?> raw) {
    final error = raw['error']?.toString().trim();
    if (error != null && error.isNotEmpty) {
      return SharedReceiptPayload(errorMessage: error);
    }

    final rawBytes = raw['bytes'];
    Uint8List? bytes;
    if (rawBytes is Uint8List) {
      bytes = rawBytes;
    } else if (rawBytes is List) {
      final ints = rawBytes.whereType<num>().map((e) => e.toInt()).toList();
      if (ints.length == rawBytes.length) {
        bytes = Uint8List.fromList(ints);
      }
    }

    final fileName = raw['fileName']?.toString().trim();
    final normalizedMime = _normalizeMimeType(
      declaredMime: raw['mimeType']?.toString().trim(),
      fileName: fileName,
    );

    if (bytes == null || bytes.isEmpty) {
      return const SharedReceiptPayload(
        errorMessage: 'Não foi possível ler o comprovante compartilhado.',
      );
    }

    if (bytes.lengthInBytes > maxSharedReceiptBytes) {
      return const SharedReceiptPayload(
        errorMessage: 'O comprovante compartilhado excede o limite de 4,5 MB.',
      );
    }

    if (normalizedMime == null) {
      return const SharedReceiptPayload(
        errorMessage:
            'Formato não suportado. Envie uma imagem (JPG, PNG, WEBP) ou PDF.',
      );
    }

    return SharedReceiptPayload(
      bytes: bytes,
      mimeType: normalizedMime,
      fileName: (fileName == null || fileName.isEmpty)
          ? (normalizedMime == 'application/pdf'
              ? 'comprovante.pdf'
              : 'comprovante.jpg')
          : fileName,
    );
  }

  static String? _normalizeMimeType({
    String? declaredMime,
    String? fileName,
  }) {
    final declared = declaredMime?.trim().toLowerCase() ?? '';
    if (declared == 'image/jpg') return 'image/jpeg';
    if (declared == 'image/jpeg' ||
        declared == 'image/png' ||
        declared == 'image/webp' ||
        declared == 'application/pdf') {
      return declared;
    }

    final dotIndex = (fileName ?? '').lastIndexOf('.');
    final ext = dotIndex >= 0 && dotIndex < (fileName!.length - 1)
        ? fileName.substring(dotIndex + 1).toLowerCase()
        : '';
    switch (ext) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
    }

    if (declared.startsWith('image/')) {
      return declared == 'image/*' ? 'image/jpeg' : declared;
    }
    return null;
  }

  final Uint8List? bytes;
  final String? mimeType;
  final String? fileName;
  final String? errorMessage;

  bool get hasValidDocument =>
      errorMessage == null &&
      bytes != null &&
      bytes!.isNotEmpty &&
      mimeType != null &&
      mimeType!.isNotEmpty;

  PickedReceiptImage toPickedReceiptImage() {
    if (!hasValidDocument) {
      throw StateError('Payload de comprovante inválido.');
    }
    return PickedReceiptImage(
      bytes: bytes!,
      mimeType: mimeType!,
      fileName: fileName ?? 'comprovante',
    );
  }

  @override
  List<Object?> get props => [
        bytes?.lengthInBytes,
        mimeType,
        fileName,
        errorMessage,
      ];
}

typedef WebSharedReceiptConsumer = Future<Map<Object?, Object?>?> Function();

/// Ponte com `MainActivity.kt` (Android) e PWA Share Target (Web)
/// para receber imagens/PDFs compartilhados ao app.
class SharedReceiptService {
  SharedReceiptService({
    MethodChannel? channel,
    WebSharedReceiptConsumer? webConsumer,
    bool? isWebOverride,
    bool? isAndroidOverride,
  })  : _channel = channel ??
            const MethodChannel(
              'br.com.financecontrol.finance_control/shared_receipt',
            ),
        _webConsumer = webConsumer ?? consumeWebSharedReceipt,
        _isWebOverride = isWebOverride,
        _isAndroidOverride = isAndroidOverride;

  final MethodChannel _channel;
  final WebSharedReceiptConsumer _webConsumer;
  final bool? _isWebOverride;
  final bool? _isAndroidOverride;
  final StreamController<SharedReceiptPayload> _streamController =
      StreamController<SharedReceiptPayload>.broadcast();
  bool _initialized = false;

  bool get _isWeb => _isWebOverride ?? PlatformInfo.isWeb;

  bool get _isAndroid => _isAndroidOverride ?? PlatformInfo.isAndroid;

  bool get isSupported => _isAndroid || _isWeb;

  Stream<SharedReceiptPayload> get sharedReceiptsStream =>
      _streamController.stream;

  void initialize() {
    if (_initialized || !isSupported) return;
    _initialized = true;
    if (!_isAndroid) return;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedReceipt' && call.arguments is Map) {
        final payload = SharedReceiptPayload.fromMap(
          call.arguments as Map<Object?, Object?>,
        );
        _streamController.add(payload);
      }
    });
  }

  Future<SharedReceiptPayload?> consumeInitialSharedReceipt() async {
    if (!isSupported) return null;
    initialize();
    if (_isWeb) {
      try {
        final raw = await _webConsumer();
        if (raw != null) {
          return SharedReceiptPayload.fromMap(raw);
        }
      } catch (_) {
        return const SharedReceiptPayload(
          errorMessage:
              'Não foi possível recuperar o comprovante compartilhado no navegador.',
        );
      }
      return null;
    }

    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'consumeInitialSharedReceipt',
      );
      if (raw is Map) {
        return SharedReceiptPayload.fromMap(raw);
      }
    } catch (_) {
      // Falha silenciosa em ambientes sem handler nativo (ex.: testes).
    }
    return null;
  }

  void dispose() {
    if (_initialized && _isAndroid) {
      _channel.setMethodCallHandler(null);
    }
    _initialized = false;
    _streamController.close();
  }
}
