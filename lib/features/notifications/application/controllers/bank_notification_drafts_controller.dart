import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/app_bootstrap_provider.dart';
import '../../../accounts/application/providers/account_providers.dart';
import '../../../categories/application/providers/category_providers.dart';
import '../../../credit_cards/application/controllers/credit_card_controller.dart';
import '../../../credit_cards/application/providers/credit_card_providers.dart';
import '../../../transactions/application/controllers/transaction_controller.dart';
import '../../../transactions/domain/entities/transaction_entity.dart';
import '../../domain/entities/bank_notification_draft.dart';
import '../../domain/services/bank_notification_parser.dart';
import '../providers/notification_providers.dart';

class BankNotificationDraftsState extends Equatable {
  const BankNotificationDraftsState({
    this.hasPermission = false,
    this.captureEnabled = true,
    this.notifyOnCapture = true,
    this.drafts = const <BankNotificationDraft>[],
    this.isSyncing = false,
    this.confirmingDraftId,
    this.errorMessage,
    this.successMessage,
  });

  final bool hasPermission;
  final bool captureEnabled;
  final bool notifyOnCapture;
  final List<BankNotificationDraft> drafts;
  final bool isSyncing;
  final String? confirmingDraftId;
  final String? errorMessage;
  final String? successMessage;

  bool get isSupportedPlatform => drafts.isNotEmpty || captureEnabled;

  BankNotificationDraftsState copyWith({
    bool? hasPermission,
    bool? captureEnabled,
    bool? notifyOnCapture,
    List<BankNotificationDraft>? drafts,
    bool? isSyncing,
    String? confirmingDraftId,
    bool clearConfirmingDraftId = false,
    String? errorMessage,
    bool clearError = false,
    String? successMessage,
    bool clearSuccess = false,
  }) {
    return BankNotificationDraftsState(
      hasPermission: hasPermission ?? this.hasPermission,
      captureEnabled: captureEnabled ?? this.captureEnabled,
      notifyOnCapture: notifyOnCapture ?? this.notifyOnCapture,
      drafts: drafts ?? this.drafts,
      isSyncing: isSyncing ?? this.isSyncing,
      confirmingDraftId: clearConfirmingDraftId
          ? null
          : (confirmingDraftId ?? this.confirmingDraftId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage:
          clearSuccess ? null : (successMessage ?? this.successMessage),
    );
  }

  @override
  List<Object?> get props => [
        hasPermission,
        captureEnabled,
        notifyOnCapture,
        drafts,
        isSyncing,
        confirmingDraftId,
        errorMessage,
        successMessage,
      ];
}

/// Gerencia rascunhos locais de notificações bancárias (capturados apenas no aparelho)
/// e executa a confirmação em 1 toque como Compra no Cartão, Despesa ou Receita.
class BankNotificationDraftsController
    extends Notifier<BankNotificationDraftsState> {
  static const int _maxStoredDrafts = 40;

  @override
  BankNotificationDraftsState build() {
    ref.listen(activeAccountsProvider, (_, __) => _rematchStoredDrafts());
    ref.listen(activeCreditCardsProvider, (_, __) => _rematchStoredDrafts());
    ref.listen(activeCategoriesProvider, (_, __) => _rematchStoredDrafts());

    final initialDrafts = _loadPersistedDrafts();
    return BankNotificationDraftsState(drafts: initialDrafts);
  }

  List<BankNotificationDraft> _loadPersistedDrafts() {
    final storage = ref.read(localStorageServiceProvider);
    final raw = storage.loadBankDraftsJson();
    if (raw == null || raw.trim().isEmpty) {
      return const <BankNotificationDraft>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <BankNotificationDraft>[];
      final accounts = ref.read(activeAccountsProvider);
      final cards = ref.read(activeCreditCardsProvider);
      final categories = ref.read(activeCategoriesProvider);
      final drafts = decoded
          .whereType<Map<String, dynamic>>()
          .map(BankNotificationDraft.fromJson)
          .where((d) => d.id.isNotEmpty && d.amountCents > 0)
          .map(
            (d) => BankNotificationParser.matchEntities(
              d,
              accounts: accounts,
              cards: cards,
              categories: categories,
            ),
          )
          .toList(growable: false)
        ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
      return drafts;
    } catch (_) {
      return const <BankNotificationDraft>[];
    }
  }

  Future<void> _persistDrafts(List<BankNotificationDraft> drafts) async {
    final capped = drafts.length > _maxStoredDrafts
        ? drafts.sublist(0, _maxStoredDrafts)
        : drafts;
    final payload = jsonEncode(
      capped.map((d) => d.toJson()).toList(growable: false),
    );
    await ref.read(localStorageServiceProvider).saveBankDraftsJson(payload);
  }

  void _rematchStoredDrafts() {
    if (state.drafts.isEmpty) return;
    final accounts = ref.read(activeAccountsProvider);
    final cards = ref.read(activeCreditCardsProvider);
    final categories = ref.read(activeCategoriesProvider);

    final updated = state.drafts
        .map(
          (draft) => BankNotificationParser.matchEntities(
            draft,
            accounts: accounts,
            cards: cards,
            categories: categories,
          ),
        )
        .toList(growable: false);

    if (updated != state.drafts) {
      state = state.copyWith(drafts: updated);
      _persistDrafts(updated);
    }
  }

  void clearBanners() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }

  Future<void> refreshAndSync() async {
    if (state.isSyncing) return;
    final service = ref.read(bankNotificationListenerServiceProvider);
    if (!service.isSupported) return;

    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final status = await service.getStatus();
      final rawItems = await service.consumePendingCapturedNotifications();

      var currentDrafts = List<BankNotificationDraft>.of(state.drafts);
      if (rawItems.isNotEmpty) {
        final storage = ref.read(localStorageServiceProvider);
        final accounts = ref.read(activeAccountsProvider);
        final cards = ref.read(activeCreditCardsProvider);
        final categories = ref.read(activeCategoriesProvider);
        final processed = storage.loadProcessedBankFingerprints().toSet();
        final existingFps = currentDrafts.map((d) => d.fingerprint).toSet();

        var added = false;
        for (final raw in rawItems) {
          final parsed = BankNotificationParser.parseRaw(
            raw,
            accounts: accounts,
            cards: cards,
            categories: categories,
          );
          if (parsed == null) continue;
          if (processed.contains(parsed.fingerprint) ||
              existingFps.contains(parsed.fingerprint)) {
            continue;
          }
          existingFps.add(parsed.fingerprint);
          currentDrafts.add(parsed);
          added = true;
        }

        if (added) {
          currentDrafts.sort((a, b) => b.postedAt.compareTo(a.postedAt));
          if (currentDrafts.length > _maxStoredDrafts) {
            currentDrafts = currentDrafts.sublist(0, _maxStoredDrafts);
          }
          await _persistDrafts(currentDrafts);
        }
      }

      if (currentDrafts.isEmpty) {
        await service.cancelDraftNotification();
      }

      state = state.copyWith(
        hasPermission: status.hasPermission,
        captureEnabled: status.captureEnabled,
        notifyOnCapture: status.notifyOnCapture,
        drafts: currentDrafts,
        isSyncing: false,
      );
    } catch (_) {
      state = state.copyWith(isSyncing: false);
    }
  }

  Future<bool> ingestRawNotificationForTesting(
    RawCapturedNotification raw,
  ) async {
    final accounts = ref.read(activeAccountsProvider);
    final cards = ref.read(activeCreditCardsProvider);
    final categories = ref.read(activeCategoriesProvider);
    final parsed = BankNotificationParser.parseRaw(
      raw,
      accounts: accounts,
      cards: cards,
      categories: categories,
    );
    if (parsed == null) return false;

    final storage = ref.read(localStorageServiceProvider);
    final processed = storage.loadProcessedBankFingerprints().toSet();
    if (processed.contains(parsed.fingerprint) ||
        state.drafts.any((d) => d.fingerprint == parsed.fingerprint)) {
      return false;
    }

    final updated = [parsed, ...state.drafts]
      ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
    state = state.copyWith(drafts: updated);
    await _persistDrafts(updated);
    return true;
  }

  Future<void> openPermissionSettings() async {
    final opened = await ref
        .read(bankNotificationListenerServiceProvider)
        .openNotificationListenerSettings();
    if (!opened) {
      state = state.copyWith(
        errorMessage:
            'Não foi possível abrir as permissões de notificação neste dispositivo.',
      );
    }
  }

  Future<void> setCaptureEnabled(bool enabled) async {
    state = state.copyWith(captureEnabled: enabled, clearError: true);
    await ref
        .read(bankNotificationListenerServiceProvider)
        .setCaptureEnabled(enabled);
  }

  Future<void> setNotifyOnCaptureEnabled(bool enabled) async {
    state = state.copyWith(notifyOnCapture: enabled, clearError: true);
    await ref
        .read(bankNotificationListenerServiceProvider)
        .setNotifyOnCaptureEnabled(enabled);
  }

  Future<bool> confirmDraftOneTap(BankNotificationDraft draft) async {
    if (state.confirmingDraftId != null) return false;

    if (!draft.isReadyForOneTap) {
      state = state.copyWith(
        errorMessage: draft.kind == BankDraftKind.cardPurchase
            ? 'Selecione o cartão e a categoria antes de confirmar.'
            : 'Selecione a conta e a categoria antes de confirmar.',
      );
      return false;
    }

    state = state.copyWith(
      confirmingDraftId: draft.id,
      clearError: true,
      clearSuccess: true,
    );

    final originNotes =
        'Capturado de notificação (${draft.bankName}): ${draft.rawBody}';
    bool ok = false;
    String? failureMessage;

    try {
      if (draft.kind == BankDraftKind.cardPurchase) {
        ok = await ref
            .read(creditCardControllerProvider.notifier)
            .recordCardPurchase(
              cardId: draft.matchedCardId!,
              categoryId: draft.matchedCategoryId!,
              description: draft.description,
              totalAmountCents: draft.amountCents,
              purchaseDate: draft.postedAt,
              totalInstallments: draft.installmentCount,
              notes: originNotes,
            );
        if (!ok) {
          failureMessage = ref.read(creditCardControllerProvider).errorMessage;
        }
      } else {
        final kind = draft.kind == BankDraftKind.income
            ? TransactionKind.income
            : TransactionKind.expense;
        final status = kind == TransactionKind.income
            ? TransactionStatus.received
            : TransactionStatus.paid;
        ok = await ref.read(transactionControllerProvider.notifier).saveTransaction(
              kind: kind,
              description: draft.description,
              amountCents: draft.amountCents,
              categoryId: draft.matchedCategoryId,
              accountId: draft.matchedAccountId,
              competencyDate: draft.postedAt,
              dueDate: kind == TransactionKind.expense ? draft.postedAt : null,
              paymentDate: draft.postedAt,
              status: status,
              notes: originNotes,
            );
        if (!ok) {
          failureMessage = ref.read(transactionControllerProvider).errorMessage;
        }
      }

      if (!ok) {
        state = state.copyWith(
          clearConfirmingDraftId: true,
          errorMessage:
              failureMessage ?? 'Não foi possível confirmar o rascunho.',
        );
        return false;
      }

      await _markCompletedAndRemove(
        draft,
        successMessage: 'Lançamento confirmado: ${draft.description}',
      );
      return true;
    } finally {
      if (state.confirmingDraftId == draft.id) {
        state = state.copyWith(clearConfirmingDraftId: true);
      }
    }
  }

  Future<void> saveDraftEdits(BankNotificationDraft updatedDraft) async {
    final nextList = state.drafts
        .map((d) => d.id == updatedDraft.id ? updatedDraft : d)
        .toList(growable: false);
    state = state.copyWith(drafts: nextList);
    await _persistDrafts(nextList);
  }

  Future<void> discardDraft(BankNotificationDraft draft) async {
    await _markCompletedAndRemove(
      draft,
      successMessage: 'Rascunho descartado.',
    );
  }

  Future<void> clearAllDrafts() async {
    if (state.drafts.isEmpty) return;
    final storage = ref.read(localStorageServiceProvider);
    final processed = [
      ...storage.loadProcessedBankFingerprints(),
      for (final draft in state.drafts) draft.fingerprint,
    ];
    await storage.saveProcessedBankFingerprints(processed);
    await _persistDrafts(const <BankNotificationDraft>[]);
    state = state.copyWith(
      drafts: const <BankNotificationDraft>[],
      successMessage: 'Todos os rascunhos pendentes foram limpos.',
    );
    ref
        .read(bankNotificationListenerServiceProvider)
        .cancelDraftNotification();
  }

  Future<void> _markCompletedAndRemove(
    BankNotificationDraft target, {
    required String successMessage,
  }) async {
    final storage = ref.read(localStorageServiceProvider);
    final processed = [
      ...storage.loadProcessedBankFingerprints(),
      target.fingerprint,
    ];
    await storage.saveProcessedBankFingerprints(processed);

    final remaining = state.drafts
        .where((d) => d.id != target.id)
        .toList(growable: false);
    await _persistDrafts(remaining);

    state = state.copyWith(
      drafts: remaining,
      clearConfirmingDraftId: true,
      successMessage: successMessage,
    );

    if (remaining.isEmpty) {
      ref
          .read(bankNotificationListenerServiceProvider)
          .cancelDraftNotification();
    }
  }
}
