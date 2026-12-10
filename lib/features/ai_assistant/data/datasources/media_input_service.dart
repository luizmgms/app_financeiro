import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/errors/failures.dart';

/// Imagem ou PDF de comprovante pronto para envio multimodal ao Assistente IA.
class PickedReceiptImage {
  const PickedReceiptImage({
    required this.bytes,
    required this.mimeType,
    required this.fileName,
  });

  final Uint8List bytes;
  final String mimeType;
  final String fileName;

  int get sizeBytes => bytes.lengthInBytes;

  bool get isPdf => mimeType.toLowerCase() == 'application/pdf';
}

abstract interface class MediaInputService {
  bool get supportsCameraCapture;

  Future<PickedReceiptImage?> captureFromCamera();

  Future<PickedReceiptImage?> pickFromGallery();

  Future<PickedReceiptImage?> pickDocument();
}

class ImagePickerMediaInputService implements MediaInputService {
  ImagePickerMediaInputService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  static const int maxReceiptBytes = 4500 * 1024;
  static const List<String> allowedDocumentExtensions = <String>[
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

  final ImagePicker _picker;

  @override
  bool get supportsCameraCapture =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<PickedReceiptImage?> captureFromCamera() => _pick(ImageSource.camera);

  @override
  Future<PickedReceiptImage?> pickFromGallery() => _pick(ImageSource.gallery);

  @override
  Future<PickedReceiptImage?> pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedDocumentExtensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw const ValidationFailure(
        'Não foi possível ler o documento selecionado.',
      );
    }
    if (bytes.lengthInBytes > maxReceiptBytes) {
      throw const ValidationFailure(
        'O documento selecionado excede 4,5 MB para análise pela IA.',
      );
    }

    final ext =
        (file.extension ?? _extractExtension(file.name)).toLowerCase().trim();
    if (!allowedDocumentExtensions.contains(ext)) {
      throw const ValidationFailure(
        'Formato não suportado. Utilize PDF, JPG, PNG ou WEBP.',
      );
    }

    final fileName = file.name.trim().isEmpty ? 'comprovante.$ext' : file.name;
    return PickedReceiptImage(
      bytes: bytes,
      mimeType: _mimeTypeForExtension(ext),
      fileName: fileName,
    );
  }

  Future<PickedReceiptImage?> _pick(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const ValidationFailure('Não foi possível ler a imagem selecionada.');
    }
    if (bytes.lengthInBytes > maxReceiptBytes) {
      throw const ValidationFailure(
        'A imagem selecionada excede 4,5 MB. Escolha ou recorte uma foto menor.',
      );
    }

    return PickedReceiptImage(
      bytes: bytes,
      mimeType: _inferMimeType(file.name, file.mimeType),
      fileName: file.name,
    );
  }

  static String _inferMimeType(String name, String? declared) {
    final normalized = declared?.trim().toLowerCase();
    if (normalized == 'image/jpg') return 'image/jpeg';
    if (normalized == 'image/jpeg' ||
        normalized == 'image/png' ||
        normalized == 'image/webp' ||
        normalized == 'application/pdf') {
      return normalized!;
    }
    final ext = _extractExtension(name).toLowerCase();
    return _mimeTypeForExtension(ext);
  }

  static String _mimeTypeForExtension(String ext) {
    return switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
  }

  static String _extractExtension(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx == -1 || idx == fileName.length - 1) return '';
    return fileName.substring(idx + 1);
  }
}
