import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/collapsible_section_card.dart';
import '../../../accounts/presentation/widgets/transfer_form_dialog.dart';
import '../../../credit_cards/presentation/widgets/card_purchase_form_dialog.dart';
import '../../domain/entities/transaction_entity.dart';
import 'transaction_form_dialog.dart';

/// Barra colapsável compartilhada de lançamentos financeiros rápidos em tamanho normal.
class FinanceQuickActionsCard extends StatelessWidget {
  const FinanceQuickActionsCard({
    super.key,
    required this.hasActiveCards,
    required this.canTransfer,
    this.extraActions = const [],
    this.extraSubtitleLabels = const [],
    this.initiallyExpanded = false,
  });

  final bool hasActiveCards;
  final bool canTransfer;
  final List<Widget> extraActions;
  final List<String> extraSubtitleLabels;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final subtitleItems = <String>[
      'Receita',
      'despesa',
      if (hasActiveCards) 'cartão',
      if (canTransfer) 'transferir',
      ...extraSubtitleLabels,
    ];

    return CollapsibleQuickActionsCard(
      accentColor: AppColors.primaryLight,
      initiallyExpanded: initiallyExpanded,
      subtitle: subtitleItems.join(', '),
      actions: [
        FilledButton.tonalIcon(
          onPressed: () => showTransactionFormDialog(
            context,
            initialKind: TransactionKind.income,
          ),
          icon: const Icon(
            Icons.trending_up_rounded,
            color: AppColors.income,
          ),
          label: const Text('Nova receita'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => showTransactionFormDialog(
            context,
            initialKind: TransactionKind.expense,
          ),
          icon: const Icon(
            Icons.trending_down_rounded,
            color: AppColors.expense,
          ),
          label: const Text('Nova despesa'),
        ),
        if (hasActiveCards)
          FilledButton.tonalIcon(
            onPressed: () => showCardPurchaseFormDialog(context),
            icon: const Icon(
              Icons.credit_card_rounded,
              color: AppColors.credit,
            ),
            label: const Text('Compra no cartão'),
          ),
        if (canTransfer)
          OutlinedButton.icon(
            onPressed: () => showTransferFormDialog(context),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: const Text('Transferir'),
          ),
        ...extraActions,
      ],
    );
  }
}
