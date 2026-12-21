import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../transactions/domain/entities/transaction_entity.dart';
import '../../domain/entities/recurring_rule_entity.dart';

/// Exibe o diálogo de confirmação para exclusão de ocorrência recorrente com
/// escolha explícita entre "Excluir somente esta" e "Excluir esta e as próximas".
Future<RecurringDeletionScope?> showRecurringOccurrenceDeleteDialog(
  BuildContext context, {
  required TransactionEntity occurrence,
  required String locale,
  required String currency,
  bool isOrphanSeries = false,
}) {
  final isCard = occurrence.kind == TransactionKind.cardPurchase ||
      occurrence.kind == TransactionKind.cardRefund;
  final formattedDate = DateFormatter.shortDate(occurrence.competencyDate);
  final formattedAmount = CurrencyFormatter.formatCents(
    occurrence.amountCents,
    locale: locale,
    currencyCode: currency,
  );

  final impactNote = isCard
      ? 'O valor será abatido da fatura e do limite utilizado do cartão.'
      : (occurrence.status.isSettled
          ? 'Se já estiver liquidada, o saldo da conta será recalculado.'
          : 'O lançamento previsto será removido.');

  final followingDescription = isOrphanSeries
      ? 'remove esta e as demais ocorrências antigas dessa série a partir desta data, sem cancelar a regra atual.'
      : 'remove esta e todas as ocorrências futuras em aberto a partir desta data, encerrando a série.';

  return showDialog<RecurringDeletionScope>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Excluir ocorrência'),
      content: SingleChildScrollView(
        child: Text(
          'Deseja excluir "${occurrence.description}" de $formattedDate ($formattedAmount)? '
          '$impactNote\n\n'
          '• Excluir somente esta: remove apenas esta data sem alterar as próximas.\n'
          '• Excluir esta e as próximas: $followingDescription',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(null),
          child: const Text('Voltar'),
        ),
        OutlinedButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(RecurringDeletionScope.onlyThis),
          child: const Text('Excluir somente esta'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
          onPressed: () => Navigator.of(dialogContext)
              .pop(RecurringDeletionScope.thisAndFollowing),
          child: const Text('Excluir esta e as próximas'),
        ),
      ],
    ),
  );
}
