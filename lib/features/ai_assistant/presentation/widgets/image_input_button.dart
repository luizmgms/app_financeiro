import 'package:flutter/material.dart';

/// Botões compactos de câmera, imagem da galeria e documento PDF (notas e comprovantes).
class ImageInputButtons extends StatelessWidget {
  const ImageInputButtons({
    super.key,
    required this.enabled,
    required this.supportsCamera,
    required this.onCaptureCamera,
    required this.onPickGallery,
    required this.onPickDocument,
  });

  final bool enabled;
  final bool supportsCamera;
  final VoidCallback onCaptureCamera;
  final VoidCallback onPickGallery;
  final VoidCallback onPickDocument;

  @override
  Widget build(BuildContext context) {
    const compactConstraints = BoxConstraints(minWidth: 34, minHeight: 34);
    const compactPadding = EdgeInsets.all(6);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: supportsCamera
              ? 'Fotografar nota fiscal ou comprovante'
              : 'Câmera indisponível neste dispositivo',
          visualDensity: VisualDensity.compact,
          constraints: compactConstraints,
          padding: compactPadding,
          onPressed: enabled && supportsCamera ? onCaptureCamera : null,
          icon: const Icon(Icons.photo_camera_outlined, size: 20),
        ),
        IconButton(
          tooltip: 'Enviar foto ou comprovante da galeria',
          visualDensity: VisualDensity.compact,
          constraints: compactConstraints,
          padding: compactPadding,
          onPressed: enabled ? onPickGallery : null,
          icon: const Icon(Icons.photo_library_outlined, size: 20),
        ),
        IconButton(
          tooltip: 'Selecionar comprovante PDF',
          visualDensity: VisualDensity.compact,
          constraints: compactConstraints,
          padding: compactPadding,
          onPressed: enabled ? onPickDocument : null,
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
        ),
      ],
    );
  }
}
