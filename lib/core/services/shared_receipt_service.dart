import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import '../../features/ai_assistant/data/datasources/media_input_service.dart';
import '../utils/platform_info.dart';

/// Payload de comprovante (imagem ou PDF) recebido via menu Compartilhar do Android.
class SharedReceiptPayload extends Equatable {
  const SharedReceiptPayload({
    this.bytes,
    this.mimeType,
    this.fileName,
    this.errorMessage,
  });

  factory SharedReceiptPayload.fromMap(Map<Object?, Object?> raw) {
    final error = raw['error']?.toString().trim();
    if (error != null && error.isNotEmpty) {
      return SharedReceiptPayload(errorMessage: error);
    }

    final rawBytes = raw['bytes'];
    final bytes = rawBytes is Uint8List ? rawBytes : null;
    final mimeType = raw['mimeType']?.toString().trim();
    final fileName = raw['fileName']?.toString().trim();

    if (bytes == null ||
        bytes.isEmpty ||
        mimeType == null ||
        mimeType.isEmpty) {
      return const SharedReceiptPayload(
        errorMessage: 'Não foi possível ler o comprovante compartilhado.',
      );
    }

    return SharedReceiptPayload(
      bytes: bytes,
      mimeType: mimeType,
      fileName: (fileName == null || fileName.isEmpty)
          ? (mimeType == 'application/pdf'
              ? 'comprovante.pdf'
              : 'comprovante.jpg')
          : fileName,
    );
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

/// Ponte com `MainActivity.kt` para receber imagens/PDFs compartilhados ao app.
class SharedReceiptService {
  SharedReceiptService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel(
              'br.com.financecontrol.finance_control/shared_receipt',
            );

  final MethodChannel _channel;
  final StreamController<SharedReceiptPayload> _streamController =
      StreamController<SharedReceiptPayload>.broadcast();
  bool _initialized = false;

  bool get isSupported => PlatformInfo.isAndroid;

  Stream<SharedReceiptPayload> get sharedReceiptsStream =>
      _streamController.stream;

  void initialize() {
    if (_initialized || !isSupported) return;
    _initialized = true;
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
    if (_initialized) {
      _channel.setMethodCallHandler(null);
      _initialized = false;
    }
    _streamController.close();
  }
}
