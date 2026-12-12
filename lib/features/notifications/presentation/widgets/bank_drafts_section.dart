import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../accounts/application/providers/account_providers.dart';
import '../../../accounts/domain/entities/account_entity.dart';
import '../../../categories/application/providers/category_providers.dart';
import '../../../categories/domain/entities/category_entity.dart';
import '../../../credit_cards/application/providers/credit_card_providers.dart';
import '../../../credit_cards/domain/entities/credit_card_entity.dart';
import '../../../profile/application/providers/profile_providers.dart';
import '../../application/providers/notification_providers.dart';
import '../../domain/entities/bank_notification_draft.dart';

/// Card com rascunhos locais capturados de notificações bancárias para
/// confirmação em 1 toque ou edição rápida antes de lançar no Firebase.
class BankDraftsCard extends ConsumerWidget {
  const BankDraftsCard({
    super.key,
    this.maxVisibleDrafts = 5,
  });

  final int maxVisibleDrafts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draftsState = ref.watch(bankNotificationDraftsControllerProvider);
    final drafts = draftsState.drafts;
    if (drafts.isEmpty) return const SizedBox.shrink();

    final accountsMap = ref.watch(accountsByIdProvider);
    final cardsMap = ref.watch(creditCardsByIdProvider);
    final categoriesMap = ref.watch(categoriesByIdProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final locale = profile?.localeCode ?? 'pt_BR';
    final currency = profile?.defaultCurrency ?? 'BRL';
    final theme = Theme.of(context);

    final visible = drafts.take(maxVisibleDrafts).toList(growable: false);
    final hiddenCount = drafts.length - visible.length;

    return Card(
      color: AppColors.primaryLight.withOpacity(0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.primaryLight.withOpacity(0.32)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        size: 20,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rascunhos detectados (${drafts.length})',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Capturados localmente no celular para confirmar em 1 toque',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (drafts.length > 1)
                  TextButton(
                    onPressed: draftsState.confirmingDraftId != null
                        ? null
                        : () => ref
                            .read(bankNotificationDraftsControllerProvider
                                .notifier)
                            .clearAllDrafts(),
                    child: const Text('Limpar tudo'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _BankDraftTile(
                draft: visible[i],
                account: visible[i].matchedAccountId == null
                    ? null
                    : accountsMap[visible[i].matchedAccountId!],
                card: visible[i].matchedCardId == null
                    ? null
                    : cardsMap[visible[i].matchedCardId!],
                category: visible[i].matchedCategoryId == null
                    ? null
                    : categoriesMap[visible[i].matchedCategoryId!],
                locale: locale,
                currency: currency,
                isConfirming: draftsState.confirmingDraftId == visible[i].id,
                isAnyBusy: draftsState.confirmingDraftId != null,
                onOneTapConfirm: () async {
                  final draft = visible[i];
                  if (!draft.isReadyForOneTap) {
                    await _openEditModal(context, ref, draft);
                    return;
                  }
                  await ref
                      .read(bankNotificationDraftsControllerProvider.notifier)
                      .confirmDraftOneTap(draft);
                },
                onEdit: () => _openEditModal(context, ref, visible[i]),
                onDiscard: () => ref
                    .read(bankNotificationDraftsControllerProvider.notifier)
                    .discardDraft(visible[i]),
              ),
            ],
            if (hiddenCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                '+ $hiddenCount rascunho(s) adicional(is) aguardando revisão.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openEditModal(
    BuildContext context,
    WidgetRef ref,
    BankNotificationDraft draft,
  ) async {
    final accounts = ref.read(activeAccountsProvider);
    final cards = ref.read(activeCreditCardsProvider);
    final categories = ref.read(activeCategoriesProvider);

    final updated = await showBankDraftEditDialog(
      context,
      initial: draft,
      accounts: accounts,
      cards: cards,
      categories: categories,
    );
    if (updated == null) return;

    final notifier =
        ref.read(bankNotificationDraftsControllerProvider.notifier);
    await notifier.saveDraftEdits(updated);
    await notifier.confirmDraftOneTap(updated);
  }
}

class _BankDraftTile extends StatelessWidget {
  const _BankDraftTile({
    required this.draft,
    required this.account,
    required this.card,
    required this.category,
    required this.locale,
    required this.currency,
    required this.isConfirming,
    required this.isAnyBusy,
    required this.onOneTapConfirm,
    required this.onEdit,
    required this.onDiscard,
  });

  final BankNotificationDraft draft;
  final AccountEntity? account;
  final CreditCardEntity? card;
  final CategoryEntity? category;
  final String locale;
  final String currency;
  final bool isConfirming;
  final bool isAnyBusy;
  final VoidCallback onOneTapConfirm;
  final VoidCallback onEdit;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = switch (draft.kind) {
      BankDraftKind.cardPurchase => AppColors.credit,
      BankDraftKind.expense => AppColors.expense,
      BankDraftKind.income => AppColors.income,
    };

    final targetLabel = switch (draft.kind) {
      BankDraftKind.cardPurchase => card != null
          ? 'Cartão ${card!.name}${draft.installmentCount > 1 ? ' (${draft.installmentCount}x)' : ''}'
          : 'Selecione o cartão',
      BankDraftKind.expense || BankDraftKind.income =>
        account != null ? 'Conta ${account!.name}' : 'Selecione a conta',
    };
    final catLabel = category?.name ?? 'Selecione a categoria';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor.withOpacity(0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${draft.bankName} • ${draft.kind.label}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      DateFormatter.shortDateTime(draft.postedAt, locale: locale),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Descartar rascunho',
                visualDensity: VisualDensity.compact,
                onPressed: isAnyBusy ? null : onDiscard,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  draft.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                CurrencyFormatter.formatCents(
                  draft.amountCents,
                  locale: locale,
                  currencyCode: currency,
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$targetLabel • $catLabel',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: draft.isReadyForOneTap
                  ? theme.colorScheme.onSurfaceVariant
                  : AppColors.warning,
              fontWeight:
                  draft.isReadyForOneTap ? FontWeight.w500 : FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: isAnyBusy ? null : onOneTapConfirm,
                icon: isConfirming
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        draft.isReadyForOneTap
                            ? Icons.check_rounded
                            : Icons.tune_rounded,
                        size: 18,
                      ),
                label: Text(
                  draft.isReadyForOneTap ? 'Confirmar' : 'Completar',
                ),
              ),
              OutlinedButton.icon(
                onPressed: isAnyBusy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Editar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Card de configuração e diagnóstico da leitura de notificações bancárias no Android.
class BankNotificationSetupCard extends ConsumerWidget {
  const BankNotificationSetupCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draftsState = ref.watch(bankNotificationDraftsControllerProvider);
    final notifier =
        ref.read(bankNotificationDraftsControllerProvider.notifier);
    final theme = Theme.of(context);

    final statusColor = !draftsState.hasPermission
        ? AppColors.warning
        : (draftsState.captureEnabled
            ? AppColors.income
            : theme.colorScheme.onSurfaceVariant);

    final statusLabel = !draftsState.hasPermission
        ? 'Permissão do Android pendente'
        : (draftsState.captureEnabled
            ? 'Captura automática ativa neste aparelho'
            : 'Captura pausada nas preferências');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_outlined, color: statusColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leitura de notificações bancárias (Android)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        statusLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sincronizar rascunhos agora',
                  onPressed:
                      draftsState.isSyncing ? null : notifier.refreshAndSync,
                  icon: const Icon(Icons.sync_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Lê compras no cartão e PIX localmente no celular sem enviar notificações cruas à nuvem e cria rascunhos para confirmação em 1 toque.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: notifier.openPermissionSettings,
                  icon: const Icon(Icons.security_rounded, size: 18),
                  label: Text(
                    draftsState.hasPermission
                        ? 'Gerenciar acesso no Android'
                        : 'Liberar leitura de notificações',
                  ),
                ),
              ],
            ),
            if (!draftsState.hasPermission) ...[
              const SizedBox(height: 8),
              Text(
                'Dica Android 13+: se "Configuração restrita" aparecer ao ativar, abra Info do app → menu ⋮ → Permitir configurações restritas.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const Divider(height: 20),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: draftsState.captureEnabled,
              onChanged: notifier.setCaptureEnabled,
              title: const Text('Capturar compras e PIX automaticamente'),
              subtitle: const Text(
                'Pausa ou retoma a criação local de rascunhos sem alterar o Android',
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: draftsState.notifyOnCapture,
              onChanged: draftsState.captureEnabled
                  ? notifier.setNotifyOnCaptureEnabled
                  : null,
              title: const Text('Avisar na barra de notificações do Android'),
              subtitle: const Text(
                'Exibe notificação local com atalho direto ao detectar uma movimentação',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<BankNotificationDraft?> showBankDraftEditDialog(
  BuildContext context, {
  required BankNotificationDraft initial,
  required List<AccountEntity> accounts,
  required List<CreditCardEntity> cards,
  required List<CategoryEntity> categories,
}) {
  return showDialog<BankNotificationDraft>(
    context: context,
    builder: (dialogContext) => _BankDraftEditDialog(
      initial: initial,
      accounts: accounts,
      cards: cards,
      categories: categories,
    ),
  );
}

class _BankDraftEditDialog extends StatefulWidget {
  const _BankDraftEditDialog({
    required this.initial,
    required this.accounts,
    required this.cards,
    required this.categories,
  });

  final BankNotificationDraft initial;
  final List<AccountEntity> accounts;
  final List<CreditCardEntity> cards;
  final List<CategoryEntity> categories;

  @override
  State<_BankDraftEditDialog> createState() => _BankDraftEditDialogState();
}

class _BankDraftEditDialogState extends State<_BankDraftEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descriptionController;
  late final TextEditingController _amountController;

  late BankDraftKind _kind;
  String? _accountId;
  String? _cardId;
  String? _categoryId;
  late int _installments;
  String? _error;

  @override
  void initState() {
    super.initState();
    _kind = widget.initial.kind;
    _descriptionController =
        TextEditingController(text: widget.initial.description);
    _amountController = TextEditingController(
      text: (widget.initial.amountCents / 100.0)
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );
    _accountId = widget.initial.matchedAccountId ??
        (widget.accounts.isNotEmpty ? widget.accounts.first.id : null);
    _cardId = widget.initial.matchedCardId ??
        (widget.cards.isNotEmpty ? widget.cards.first.id : null);
    _categoryId = widget.initial.matchedCategoryId;
    _installments = widget.initial.installmentCount;
    _normalizeSelections();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  List<CategoryEntity> get _matchingCategories {
    final targetType = _kind == BankDraftKind.income
        ? CategoryType.income
        : CategoryType.expense;
    return widget.categories
        .where((c) => c.type == targetType)
        .toList(growable: false);
  }

  void _normalizeSelections() {
    final cats = _matchingCategories;
    if (!cats.any((c) => c.id == _categoryId)) {
      _categoryId = cats.isNotEmpty ? cats.first.id : null;
    }
    if (!widget.accounts.any((a) => a.id == _accountId)) {
      _accountId = widget.accounts.isNotEmpty ? widget.accounts.first.id : null;
    }
    if (!widget.cards.any((c) => c.id == _cardId)) {
      _cardId = widget.cards.isNotEmpty ? widget.cards.first.id : null;
    }
  }

  void _submit() {
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final amountCents = CurrencyFormatter.parseToCents(_amountController.text);
    if (amountCents == null || amountCents <= 0) {
      setState(() => _error = 'Informe um valor maior que zero.');
      return;
    }

    if (_kind == BankDraftKind.cardPurchase &&
        (_cardId == null || _cardId!.isEmpty)) {
      setState(() => _error = 'Selecione um cartão de crédito.');
      return;
    }
    if (_kind != BankDraftKind.cardPurchase &&
        (_accountId == null || _accountId!.isEmpty)) {
      setState(() => _error = 'Selecione uma conta financeira.');
      return;
    }
    if (_categoryId == null || _categoryId!.isEmpty) {
      setState(() => _error = 'Selecione uma categoria.');
      return;
    }

    Navigator.of(context).pop(
      widget.initial.copyWith(
        kind: _kind,
        description: _descriptionController.text.trim(),
        amountCents: amountCents,
        installmentCount: _kind == BankDraftKind.cardPurchase ? _installments : 1,
        matchedAccountId: _accountId,
        clearMatchedAccountId: _accountId == null,
        matchedCardId: _cardId,
        clearMatchedCardId: _cardId == null,
        matchedCategoryId: _categoryId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = _matchingCategories;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      title: const Text('Revisar rascunho bancário'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.initial.rawBody.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceVariant.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${widget.initial.bankName}: ${widget.initial.rawBody}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                ],
                SegmentedButton<BankDraftKind>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: BankDraftKind.cardPurchase,
                      label: Text('Cartão'),
                    ),
                    ButtonSegment(
                      value: BankDraftKind.expense,
                      label: Text('Despesa'),
                    ),
                    ButtonSegment(
                      value: BankDraftKind.income,
                      label: Text('Receita'),
                    ),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (sel) {
                    setState(() {
                      _kind = sel.first;
                      _normalizeSelections();
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Descrição',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Informe a descrição.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Valor (R\$)',
                  ),
                  validator: (val) {
                    final parsed = CurrencyFormatter.parseToCents(val ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Informe um valor válido.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                if (_kind == BankDraftKind.cardPurchase) ...[
                  DropdownButtonFormField<String>(
                    value: widget.cards.any((c) => c.id == _cardId)
                        ? _cardId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cartão de crédito',
                    ),
                    items: [
                      for (final card in widget.cards)
                        DropdownMenuItem(
                          value: card.id,
                          child: Text(
                            card.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _cardId = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: _installments,
                    decoration: const InputDecoration(labelText: 'Parcelas'),
                    items: [
                      for (var i = 1; i <= 12; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(i == 1 ? 'À vista (1x)' : '${i}x'),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _installments = value);
                      }
                    },
                  ),
                ] else
                  DropdownButtonFormField<String>(
                    value: widget.accounts.any((a) => a.id == _accountId)
                        ? _accountId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Conta'),
                    items: [
                      for (final account in widget.accounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            account.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _accountId = value),
                  ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [
                    for (final category in categories)
                      DropdownMenuItem(
                        value: category.id,
                        child: Text(
                          category.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _categoryId = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Confirmar e salvar'),
        ),
      ],
    );
  }
}
