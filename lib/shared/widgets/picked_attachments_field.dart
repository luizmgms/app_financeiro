import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/failures.dart';
import '../../core/errors/firebase_error_mapper.dart';
import '../../core/services/attachment_storage_service.dart';
import '../../features/transactions/application/providers/transaction_providers.dart';

/// Seletor reutilizável de comprovantes locais (imagem ou PDF) para formulários
/// de transferência, compra no cartão e pagamento de fatura.
class PickedAttachmentsField extends ConsumerStatefulWidget {
  const PickedAttachmentsField({
    super.key,
    required this.attachments,
    required this.onAdded,
    required this.onRemoved,
    required this.onError,
    this.enabled = true,
    this.title = 'Comprovantes e anexos',
  });

  final List<PickedAttachment> attachments;
  final ValueChanged<PickedAttachment> onAdded;
  final ValueChanged<PickedAttachment> onRemoved;
  final ValueChanged<String> onError;
  final bool enabled;
  final String title;

  @override
  ConsumerState<PickedAttachmentsField> createState() =>
      _PickedAttachmentsFieldState();
}

class _PickedAttachmentsFieldState
    extends ConsumerState<PickedAttachmentsField> {
  Future<void> _pickAttachment() async {
    try {
      final picked =
          await ref.read(attachmentStorageServiceProvider).pickAttachment();
      if (picked != null && mounted) {
        widget.onAdded(picked);
      }
    } on Failure catch (failure) {
      if (mounted) {
        widget.onError(failure.message);
      }
    } catch (error) {
      if (mounted) {
        widget.onError(
          formatUnexpectedFailureMessage(
            error,
            fallbackMessage: 'Não foi possível selecionar o arquivo.',
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              widget.title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            TextButton.icon(
              onPressed: widget.enabled ? _pickAttachment : null,
              icon: const Icon(Icons.attach_file_rounded, size: 18),
              label: const Text('Anexar'),
            ),
          ],
        ),
        for (final picked in widget.attachments)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: picked.isImage
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(
                      picked.bytes,
                      width: 32,
                      height: 32,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.image_outlined),
                    ),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            title: Text(picked.name, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              'Pronto para envio (${(picked.sizeBytes / 1024).toStringAsFixed(1)} KB)',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed:
                  widget.enabled ? () => widget.onRemoved(picked) : null,
            ),
          ),
      ],
    );
  }
}
