import 'dart:async';
import 'package:finance_control/core/services/attachment_storage_service.dart';
import 'package:finance_control/core/services/firebase_bootstrap_service.dart';
import 'package:finance_control/core/services/local_storage_service.dart';
import 'package:finance_control/core/services/notification_service.dart';
import 'package:finance_control/core/theme/app_theme.dart';
import 'package:finance_control/features/accounts/application/providers/account_providers.dart';
import 'package:finance_control/features/accounts/domain/entities/account_entity.dart';
import 'package:finance_control/features/accounts/domain/repositories/account_repository.dart';
import 'package:finance_control/features/authentication/application/providers/auth_providers.dart';
import 'package:finance_control/features/authentication/domain/entities/auth_user.dart';
import 'package:finance_control/features/authentication/domain/repositories/auth_repository.dart';
import 'package:finance_control/features/categories/application/providers/category_providers.dart';
import 'package:finance_control/features/categories/domain/constants/default_categories.dart';
import 'package:finance_control/features/categories/domain/entities/category_entity.dart';
import 'package:finance_control/features/categories/domain/repositories/category_repository.dart';
import 'package:finance_control/features/credit_cards/application/providers/credit_card_providers.dart';
import 'package:finance_control/features/credit_cards/domain/entities/credit_card_entity.dart';
import 'package:finance_control/features/credit_cards/domain/entities/invoice_entity.dart';
import 'package:finance_control/features/credit_cards/domain/repositories/credit_card_repository.dart';
import 'package:finance_control/features/credit_cards/domain/services/credit_card_cycle_calculator.dart';
import 'package:finance_control/features/installments/domain/entities/installment_plan_entity.dart';
import 'package:finance_control/features/notifications/application/controllers/notification_controller.dart';
import 'package:finance_control/features/notifications/application/providers/notification_providers.dart';
import 'package:finance_control/features/notifications/domain/entities/app_notification_entity.dart';
import 'package:finance_control/features/notifications/domain/repositories/notification_repository.dart';
import 'package:finance_control/features/notifications/domain/services/notification_evaluation_service.dart';
import 'package:finance_control/features/notifications/presentation/pages/notifications_page.dart';
import 'package:finance_control/features/notifications/presentation/widgets/custom_reminder_dialog.dart';
import 'package:finance_control/features/profile/application/providers/profile_providers.dart';
import 'package:finance_control/features/profile/domain/entities/user_profile.dart';
import 'package:finance_control/features/profile/domain/repositories/profile_repository.dart';
import 'package:finance_control/features/recurring/application/controllers/recurring_controller.dart';
import 'package:finance_control/features/recurring/application/providers/recurring_providers.dart';
import 'package:finance_control/features/recurring/domain/entities/recurring_rule_entity.dart';
import 'package:finance_control/features/recurring/domain/repositories/recurring_repository.dart';
import 'package:finance_control/features/recurring/domain/services/recurring_schedule_calculator.dart';
import 'package:finance_control/features/recurring/presentation/pages/recurring_page.dart';
import 'package:finance_control/features/recurring/presentation/widgets/recurring_rule_form_dialog.dart';
import 'package:finance_control/features/transactions/application/providers/transaction_providers.dart';
import 'package:finance_control/features/transactions/domain/entities/transaction_attachment.dart';
import 'package:finance_control/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finance_control/features/transactions/domain/repositories/transaction_repository.dart';
import 'package:finance_control/shared/providers/app_bootstrap_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Stage4Store {
  final List<CategoryEntity> categories = [];
  final List<AccountEntity> accounts = [];
  final List<CreditCardEntity> cards = [];
  final List<InvoiceEntity> invoices = [];
  final List<TransactionEntity> transactions = [];
  final List<RecurringRuleEntity> rules = [];
  final List<AppNotificationEntity> notifications = [];
  final List<String> registeredTokens = [];
  UserProfile profile = UserProfile(
    uid: 'u_stage4',
    displayName: 'Luiz',
    email: 'luiz@financecontrol.app',
    reminderDaysBefore: 3,
    notificationsEnabled: true,
    pushNotificationsEnabled: false,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 1),
  );

  final categoriesController =
      StreamController<List<CategoryEntity>>.broadcast();
  final accountsController = StreamController<List<AccountEntity>>.broadcast();
  final cardsController = StreamController<List<CreditCardEntity>>.broadcast();
  final invoicesController = StreamController<List<InvoiceEntity>>.broadcast();
  final txController = StreamController<List<TransactionEntity>>.broadcast();
  final rulesController =
      StreamController<List<RecurringRuleEntity>>.broadcast();
  final notificationsController =
      StreamController<List<AppNotificationEntity>>.broadcast();
  final profileController = StreamController<UserProfile?>.broadcast();

  void emitAll() {
    categoriesController.add(List.unmodifiable(categories));
    accountsController.add(List.unmodifiable(accounts));
    cardsController.add(List.unmodifiable(cards));
    invoicesController.add(List.unmodifiable(invoices));
    txController.add(List.unmodifiable(transactions));
    rulesController.add(List.unmodifiable(rules));
    notificationsController.add(List.unmodifiable(notifications));
    profileController.add(profile);
  }

  void dispose() {
    categoriesController.close();
    accountsController.close();
    cardsController.close();
    invoicesController.close();
    txController.close();
    rulesController.close();
    notificationsController.close();
    profileController.close();
  }
}

class _FakeAuthRepo implements AuthRepository {
  static const user = AuthUser(
    uid: 'u_stage4',
    email: 'luiz@financecontrol.app',
    displayName: 'Luiz',
  );
  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(user);
  @override
  AuthUser? get currentUser => user;
  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      user;
  @override
  Future<AuthUser> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async =>
      user;
  @override
  Future<AuthUser> signInWithGoogle() async => user;
  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}
  @override
  Future<void> updateDisplayName(String displayName) async {}
  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}
  @override
  Future<void> reauthenticateWithPassword(String currentPassword) async {}
  @override
  Future<void> deleteCurrentAuthUser() async {}
  @override
  Future<void> signOut() async {}
}

class _FakeProfileRepo implements ProfileRepository {
  _FakeProfileRepo(this.store);
  final _Stage4Store store;
  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    yield store.profile;
    yield* store.profileController.stream;
  }

  @override
  Future<UserProfile> ensureProfile({required AuthUser user}) async =>
      store.profile;
  @override
  Future<void> updateProfile(UserProfile profile) async {
    store.profile = profile;
    store.emitAll();
  }

  @override
  Future<void> deleteUserData(String uid) async {}
}

class _FakeCategoryRepo implements CategoryRepository {
  _FakeCategoryRepo(this.store);
  final _Stage4Store store;
  @override
  Stream<List<CategoryEntity>> watchCategories(String userId) async* {
    yield List.unmodifiable(store.categories);
    yield* store.categoriesController.stream;
  }

  @override
  Future<void> seedDefaultCategoriesIfNeeded(String userId) async {}
  @override
  Future<CategoryEntity> createCategory({
    required String userId,
    required CategoryEntity category,
  }) async =>
      category;
  @override
  Future<void> updateCategory({
    required String userId,
    required CategoryEntity category,
  }) async {}
  @override
  Future<void> setArchived({
    required String userId,
    required String categoryId,
    required bool archived,
  }) async {}
  @override
  Future<void> deleteCategory({
    required String userId,
    required String categoryId,
  }) async {}
}

class _FakeAccountRepo implements AccountRepository {
  _FakeAccountRepo(this.store);
  final _Stage4Store store;
  @override
  Stream<List<AccountEntity>> watchAccounts(String userId) async* {
    yield List.unmodifiable(store.accounts);
    yield* store.accountsController.stream;
  }

  @override
  Future<AccountEntity> createAccount({
    required String userId,
    required AccountEntity account,
  }) async =>
      account;
  @override
  Future<void> updateAccount({
    required String userId,
    required AccountEntity account,
  }) async {}
  @override
  Future<void> setArchived({
    required String userId,
    required String accountId,
    required bool archived,
  }) async {}
  @override
  Future<void> deleteAccount({
    required String userId,
    required String accountId,
  }) async {}
  @override
  Future<void> transferBetweenAccounts({
    required String userId,
    required String sourceAccountId,
    required String destinationAccountId,
    required int amountCents,
    required DateTime transferDate,
    required String description,
    String? notes,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {}
}

class _FakeTransactionRepo implements TransactionRepository {
  _FakeTransactionRepo(this.store);
  final _Stage4Store store;
  @override
  Stream<List<TransactionEntity>> watchTransactions(String userId) async* {
    yield List.unmodifiable(store.transactions);
    yield* store.txController.stream;
  }

  @override
  Future<TransactionEntity> createTransaction({
    required String userId,
    required TransactionEntity transaction,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async =>
      transaction;
  @override
  Future<TransactionEntity> updateTransaction({
    required String userId,
    required TransactionEntity transaction,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
    List<TransactionAttachment> removedAttachments =
        const <TransactionAttachment>[],
  }) async {
    final idx = store.transactions.indexWhere((t) => t.id == transaction.id);
    if (idx != -1) {
      store.transactions[idx] = transaction;
      store.emitAll();
    }
    return transaction;
  }

  @override
  Future<void> markAsSettled({
    required String userId,
    required String transactionId,
    DateTime? paymentDate,
  }) async {
    final idx = store.transactions.indexWhere((t) => t.id == transactionId);
    if (idx != -1) {
      final tx = store.transactions[idx];
      store.transactions[idx] = tx.copyWith(
        status: tx.kind == TransactionKind.income
            ? TransactionStatus.received
            : TransactionStatus.paid,
        paymentDate: paymentDate ?? DateTime.now(),
      );
      store.emitAll();
    }
  }

  @override
  Future<void> deleteTransaction({
    required String userId,
    required TransactionEntity transaction,
  }) async {
    final idx = store.transactions.indexWhere((t) => t.id == transaction.id);
    if (idx == -1) return;
    final existing = store.transactions[idx];
    if ((existing.kind == TransactionKind.cardPurchase ||
            existing.kind == TransactionKind.cardRefund) &&
        existing.invoiceId != null) {
      final invIdx =
          store.invoices.indexWhere((inv) => inv.id == existing.invoiceId);
      if (invIdx != -1) {
        final inv = store.invoices[invIdx];
        if (inv.status == InvoiceStatus.paid) {
          throw StateError('Fatura já paga');
        }
        final isRefund = existing.kind == TransactionKind.cardRefund;
        final nextTotal = (inv.totalAmountCents +
                (isRefund ? existing.amountCents : -existing.amountCents))
            .clamp(0, 1 << 60);
        final hasOtherTx = store.transactions
            .any((t) => t.id != existing.id && t.invoiceId == inv.id);
        if (nextTotal == 0 && inv.paidAmountCents == 0 && !hasOtherTx) {
          store.invoices.removeAt(invIdx);
        } else {
          store.invoices[invIdx] = inv.copyWith(totalAmountCents: nextTotal);
        }
      }
      if (existing.cardId != null) {
        final cIdx = store.cards.indexWhere((c) => c.id == existing.cardId);
        if (cIdx != -1) {
          final isRefund = existing.kind == TransactionKind.cardRefund;
          final nextUsed = (store.cards[cIdx].usedLimitCents +
                  (isRefund ? existing.amountCents : -existing.amountCents))
              .clamp(0, 1 << 60);
          store.cards[cIdx] = store.cards[cIdx].copyWith(
            usedLimitCents: nextUsed,
          );
        }
      }
    }
    if (existing.recurringId != null && existing.occurrenceKey != null) {
      final rIdx = store.rules.indexWhere((r) => r.id == existing.recurringId);
      if (rIdx != -1) {
        final rule = store.rules[rIdx];
        if (!rule.skippedOccurrenceKeys.contains(existing.occurrenceKey)) {
          store.rules[rIdx] = rule.copyWith(
            skippedOccurrenceKeys: [
              ...rule.skippedOccurrenceKeys,
              existing.occurrenceKey!,
            ],
          );
        }
      }
    }
    store.transactions.removeAt(idx);
    store.emitAll();
  }
}

class _FakeCreditCardRepo implements CreditCardRepository {
  _FakeCreditCardRepo(this.store);
  final _Stage4Store store;
  @override
  Stream<List<CreditCardEntity>> watchCards(String userId) async* {
    yield List.unmodifiable(store.cards);
    yield* store.cardsController.stream;
  }

  @override
  Stream<List<InvoiceEntity>> watchInvoices(String userId) async* {
    yield List.unmodifiable(store.invoices);
    yield* store.invoicesController.stream;
  }

  @override
  Stream<List<InstallmentPlanEntity>> watchInstallmentPlans(String userId) =>
      Stream.value(const <InstallmentPlanEntity>[]);
  @override
  Future<CreditCardEntity> createCard({
    required String userId,
    required CreditCardEntity card,
  }) async =>
      card;
  @override
  Future<void> updateCard({
    required String userId,
    required CreditCardEntity card,
  }) async {}
  @override
  Future<void> setArchived({
    required String userId,
    required String cardId,
    required bool archived,
  }) async {}
  @override
  Future<void> deleteCard({
    required String userId,
    required String cardId,
  }) async {}
  @override
  Future<void> recordCardPurchase({
    required String userId,
    required String cardId,
    required String categoryId,
    required String description,
    required int totalAmountCents,
    required int installmentCount,
    required DateTime purchaseDate,
    String? notes,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {}
  @override
  Future<void> recordCardStandaloneRefund({
    required String userId,
    required String cardId,
    required String categoryId,
    required String description,
    required int amountCents,
    required DateTime refundDate,
    String? notes,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {}
  @override
  Future<void> recordAccountInstallmentPurchase({
    required String userId,
    required String accountId,
    required String categoryId,
    required String description,
    required int totalAmountCents,
    required int installmentCount,
    required DateTime purchaseDate,
    required DateTime firstDueDate,
    String? notes,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {}
  @override
  Future<void> payInvoice({
    required String userId,
    required String invoiceId,
    required String paymentAccountId,
    required DateTime paymentDate,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {}
  @override
  Future<void> refundOrCancelCardPurchase({
    required String userId,
    required String transactionId,
    bool cancelAllPlanInstallments = true,
  }) async {}
}

class _FakeRecurringRepo implements RecurringRepository {
  _FakeRecurringRepo(this.store);
  final _Stage4Store store;

  @override
  Stream<List<RecurringRuleEntity>> watchRules(String userId) async* {
    yield List.unmodifiable(store.rules);
    yield* store.rulesController.stream;
  }

  @override
  Future<RecurringRuleEntity> createRule({
    required String userId,
    required RecurringRuleEntity rule,
    DateTime? referenceDate,
  }) async {
    final created = rule.copyWith(id: 'rec_${store.rules.length + 1}');
    store.rules.add(created);
    await _generateForRule(created, referenceDate ?? DateTime.now());
    store.emitAll();
    return created;
  }

  @override
  Future<void> updateRule({
    required String userId,
    required RecurringRuleEntity rule,
  }) async {
    final idx = store.rules.indexWhere((r) => r.id == rule.id);
    if (idx != -1) {
      final oldRule = store.rules[idx];
      final paidInvoiceIds = store.invoices
          .where((inv) => inv.status == InvoiceStatus.paid)
          .map((inv) => inv.id)
          .toSet();
      final plan = RecurringScheduleCalculator.planReconciliationForRuleUpdate(
        oldRule: oldRule,
        updatedRule: rule,
        existingOccurrences:
            store.transactions.where((t) => t.recurringId == rule.id),
        paidInvoiceIds: paidInvoiceIds,
      );

      for (final item in plan.toDelete) {
        if ((item.kind == TransactionKind.cardPurchase ||
                item.kind == TransactionKind.cardRefund) &&
            item.cardId != null) {
          final sign = item.kind == TransactionKind.cardRefund ? 1 : -1;
          final cIdx = store.cards.indexWhere((c) => c.id == item.cardId);
          if (cIdx != -1) {
            store.cards[cIdx] = store.cards[cIdx].copyWith(
              usedLimitCents: (store.cards[cIdx].usedLimitCents +
                      sign * item.amountCents)
                  .clamp(0, 1 << 60),
            );
          }
          if (item.invoiceId != null) {
            final invIdx =
                store.invoices.indexWhere((inv) => inv.id == item.invoiceId);
            if (invIdx != -1) {
              final inv = store.invoices[invIdx];
              final nextTotal =
                  (inv.totalAmountCents + sign * item.amountCents)
                      .clamp(0, 1 << 60);
              final hasOther = store.transactions.any(
                (t) =>
                    t.invoiceId == inv.id &&
                    !plan.toDelete.any((d) => d.id == t.id),
              );
              if (nextTotal == 0 && inv.paidAmountCents == 0 && !hasOther) {
                store.invoices.removeAt(invIdx);
              } else {
                store.invoices[invIdx] =
                    inv.copyWith(totalAmountCents: nextTotal);
              }
            }
          }
        }
        store.transactions.removeWhere((t) => t.id == item.id);
      }

      for (final patch in plan.toUpdate) {
        final tIdx =
            store.transactions.indexWhere((t) => t.id == patch.transaction.id);
        if (tIdx != -1) {
          final oldTx = store.transactions[tIdx];
          store.transactions[tIdx] = oldTx.copyWith(
            description: patch.description,
            amountCents: patch.amountCents,
            categoryId: patch.categoryId,
            notes: patch.notes,
            clearNotes: patch.notes == null,
          );
          if (patch.amountDeltaCents != 0 &&
              oldTx.kind == TransactionKind.cardPurchase) {
            if (oldTx.cardId != null) {
              final cIdx = store.cards.indexWhere((c) => c.id == oldTx.cardId);
              if (cIdx != -1) {
                store.cards[cIdx] = store.cards[cIdx].copyWith(
                  usedLimitCents: (store.cards[cIdx].usedLimitCents +
                          patch.amountDeltaCents)
                      .clamp(0, 1 << 60),
                );
              }
            }
            if (oldTx.invoiceId != null) {
              final invIdx =
                  store.invoices.indexWhere((i) => i.id == oldTx.invoiceId);
              if (invIdx != -1) {
                store.invoices[invIdx] = store.invoices[invIdx].copyWith(
                  totalAmountCents: (store.invoices[invIdx].totalAmountCents +
                          patch.amountDeltaCents)
                      .clamp(0, 1 << 60),
                );
              }
            }
          }
        }
      }

      store.rules[idx] = rule;
      if (rule.status == RecurringStatus.active) {
        await _generateForRule(rule, DateTime.now());
      }
      store.emitAll();
    }
  }

  @override
  Future<void> setStatus({
    required String userId,
    required String ruleId,
    required RecurringStatus status,
  }) async {
    final idx = store.rules.indexWhere((r) => r.id == ruleId);
    if (idx != -1) {
      store.rules[idx] = store.rules[idx].copyWith(status: status);
      if (status == RecurringStatus.active) {
        await _generateForRule(store.rules[idx], DateTime.now());
      }
      store.emitAll();
    }
  }

  @override
  Future<void> deleteRule({
    required String userId,
    required String ruleId,
  }) async {
    store.rules.removeWhere((r) => r.id == ruleId);
    store.emitAll();
  }

  @override
  Future<int> syncOccurrences({
    required String userId,
    DateTime? referenceDate,
  }) async {
    final ref = referenceDate ?? DateTime.now();
    var added = 0;
    for (final rule in store.rules.where((r) => r.status == RecurringStatus.active)) {
      added += await _generateForRule(rule, ref);
    }
    store.emitAll();
    return added;
  }

  Future<int> _generateForRule(
    RecurringRuleEntity rule,
    DateTime referenceDate,
  ) async {
    final specs = RecurringScheduleCalculator.computeOccurrencesInWindow(
      rule: rule,
      referenceDate: referenceDate,
    );
    var count = 0;
    for (final spec in specs) {
      if (store.transactions.any((tx) => tx.id == spec.transactionDocId)) {
        continue;
      }
      final now = DateTime.now();
      if (rule.isCardTarget) {
        final cardIdx = store.cards.indexWhere((c) => c.id == rule.cardId);
        if (cardIdx == -1) continue;
        final card = store.cards[cardIdx];
        final cycle = CreditCardCycleCalculator.resolveInvoiceForPurchase(
          cardId: card.id,
          purchaseDate: spec.scheduledDate,
          closingDay: card.closingDay,
          dueDay: card.dueDay,
        );
        final invIdx =
            store.invoices.indexWhere((inv) => inv.id == cycle.invoiceId);
        if (invIdx != -1) {
          store.invoices[invIdx] = store.invoices[invIdx].copyWith(
            totalAmountCents:
                store.invoices[invIdx].totalAmountCents + rule.amountCents,
          );
        } else {
          store.invoices.add(
            InvoiceEntity(
              id: cycle.invoiceId,
              cardId: card.id,
              referenceYear: cycle.referenceYear,
              referenceMonth: cycle.referenceMonth,
              closingDate: cycle.closingDate,
              dueDate: cycle.dueDate,
              totalAmountCents: rule.amountCents,
              paidAmountCents: 0,
              status: InvoiceStatus.open,
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
        store.cards[cardIdx] =
            card.copyWith(usedLimitCents: card.usedLimitCents + rule.amountCents);

        store.transactions.add(
          TransactionEntity(
            id: spec.transactionDocId,
            kind: TransactionKind.cardPurchase,
            description: rule.description,
            amountCents: rule.amountCents,
            categoryId: rule.categoryId,
            cardId: card.id,
            invoiceId: cycle.invoiceId,
            recurringId: rule.id,
            occurrenceKey: spec.occurrenceKey,
            competencyDate: spec.scheduledDate,
            dueDate: cycle.dueDate,
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        store.transactions.add(
          TransactionEntity(
            id: spec.transactionDocId,
            kind: rule.kind == RecurringKind.income
                ? TransactionKind.income
                : TransactionKind.expense,
            description: rule.description,
            amountCents: rule.amountCents,
            categoryId: rule.categoryId,
            accountId: rule.accountId,
            recurringId: rule.id,
            occurrenceKey: spec.occurrenceKey,
            competencyDate: spec.scheduledDate,
            dueDate: spec.scheduledDate,
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      count++;
    }
    return count;
  }

  @override
  Future<void> updateSingleCardOccurrence({
    required String userId,
    required String transactionId,
    required String description,
    required int amountCents,
    String? notes,
  }) async {
    final idx = store.transactions.indexWhere((t) => t.id == transactionId);
    if (idx != -1) {
      final old = store.transactions[idx];
      final delta = amountCents - old.amountCents;
      store.transactions[idx] = old.copyWith(
        description: description,
        amountCents: amountCents,
        notes: notes,
      );
      if (delta != 0 && old.cardId != null) {
        final cIdx = store.cards.indexWhere((c) => c.id == old.cardId);
        if (cIdx != -1) {
          store.cards[cIdx] = store.cards[cIdx].copyWith(
            usedLimitCents: store.cards[cIdx].usedLimitCents + delta,
          );
        }
      }
      store.emitAll();
    }
  }

  @override
  Future<void> deleteThisAndFollowingOccurrences({
    required String userId,
    required TransactionEntity anchorOccurrence,
  }) async {
    final recurringId = anchorOccurrence.recurringId;
    if (recurringId == null || recurringId.isEmpty) return;

    final rIdx = store.rules.indexWhere((r) => r.id == recurringId);
    final rule = rIdx == -1 ? null : store.rules[rIdx];
    final paidInvoiceIds = store.invoices
        .where((inv) => inv.status == InvoiceStatus.paid)
        .map((inv) => inv.id)
        .toSet();

    final plan = RecurringScheduleCalculator.planThisAndFollowingDeletion(
      rule: rule,
      targetOccurrence: anchorOccurrence,
      allRuleOccurrences:
          store.transactions.where((t) => t.recurringId == recurringId),
      paidInvoiceIds: paidInvoiceIds,
    );

    for (final item in plan.toDelete) {
      if ((item.kind == TransactionKind.cardPurchase ||
              item.kind == TransactionKind.cardRefund) &&
          item.cardId != null) {
        final sign = item.kind == TransactionKind.cardRefund ? 1 : -1;
        final cIdx = store.cards.indexWhere((c) => c.id == item.cardId);
        if (cIdx != -1) {
          store.cards[cIdx] = store.cards[cIdx].copyWith(
            usedLimitCents:
                (store.cards[cIdx].usedLimitCents + sign * item.amountCents)
                    .clamp(0, 1 << 60),
          );
        }
        if (item.invoiceId != null) {
          final invIdx =
              store.invoices.indexWhere((inv) => inv.id == item.invoiceId);
          if (invIdx != -1) {
            final inv = store.invoices[invIdx];
            final nextTotal =
                (inv.totalAmountCents + sign * item.amountCents).clamp(0, 1 << 60);
            final hasOther = store.transactions.any(
              (t) =>
                  t.invoiceId == inv.id &&
                  !plan.toDelete.any((d) => d.id == t.id),
            );
            if (nextTotal == 0 && inv.paidAmountCents == 0 && !hasOther) {
              store.invoices.removeAt(invIdx);
            } else {
              store.invoices[invIdx] = inv.copyWith(totalAmountCents: nextTotal);
            }
          }
        }
      }
      if (item.accountId != null) {
        final delta = item.signedBalanceDeltaForAccount(item.accountId!);
        if (delta != 0) {
          final aIdx = store.accounts.indexWhere((a) => a.id == item.accountId);
          if (aIdx != -1) {
            store.accounts[aIdx] = store.accounts[aIdx].copyWith(
              currentBalanceCents:
                  store.accounts[aIdx].currentBalanceCents - delta,
            );
          }
        }
      }
      store.transactions.removeWhere((t) => t.id == item.id);
    }

    if (rIdx != -1 && plan.updatedRule != null) {
      store.rules[rIdx] = plan.updatedRule!;
    }
    store.emitAll();
  }
}

class _FakeNotificationRepo implements NotificationRepository {
  _FakeNotificationRepo(this.store);
  final _Stage4Store store;

  @override
  Stream<List<AppNotificationEntity>> watchNotifications(String userId) async* {
    yield List.unmodifiable(store.notifications);
    yield* store.notificationsController.stream;
  }

  @override
  Future<int> syncSystemAlerts({
    required String userId,
    required List<AppNotificationEntity> candidates,
  }) async {
    var created = 0;
    for (final item in candidates) {
      if (store.notifications.any((n) => n.id == item.id)) continue;
      store.notifications.add(item);
      created++;
    }
    store.emitAll();
    return created;
  }

  @override
  Future<AppNotificationEntity> createCustomReminder({
    required String userId,
    required String title,
    required String body,
    required DateTime scheduledFor,
    String? referenceId,
  }) async {
    final now = DateTime.now();
    final created = AppNotificationEntity(
      id: 'custom_${store.notifications.length + 1}',
      title: title,
      body: body,
      type: NotificationType.customReminder,
      referenceId: referenceId,
      scheduledFor: scheduledFor,
      isRead: false,
      isCustom: true,
      createdAt: now,
      updatedAt: now,
    );
    store.notifications.add(created);
    store.emitAll();
    return created;
  }

  @override
  Future<void> markAsRead({
    required String userId,
    required String notificationId,
    required bool isRead,
  }) async {
    final idx = store.notifications.indexWhere((n) => n.id == notificationId);
    if (idx != -1) {
      store.notifications[idx] =
          store.notifications[idx].copyWith(isRead: isRead);
      store.emitAll();
    }
  }

  @override
  Future<void> markAllAsRead(String userId) async {
    for (var i = 0; i < store.notifications.length; i++) {
      store.notifications[i] = store.notifications[i].copyWith(isRead: true);
    }
    store.emitAll();
  }

  @override
  Future<void> deleteNotification({
    required String userId,
    required String notificationId,
  }) async {
    store.notifications.removeWhere((n) => n.id == notificationId);
    store.emitAll();
  }

  @override
  Future<void> registerDeviceToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    store.registeredTokens.add('$platform:$token');
  }
}

ProviderContainer _makeStage4Container(_Stage4Store store) {
  return ProviderContainer(
    overrides: [
      localStorageServiceProvider.overrideWithValue(LocalStorageService()),
      appBootstrapStateProvider.overrideWithValue(
        const AppBootstrapState(
          firebase: FirebaseBootstrapState(
            status: FirebaseConnectionStatus.connected,
            message: 'Conectado',
            projectId: 'finance-test',
          ),
          localStorageInitialized: true,
        ),
      ),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
      currentAuthUserProvider.overrideWithValue(_FakeAuthRepo.user),
      profileRepositoryProvider.overrideWithValue(_FakeProfileRepo(store)),
      categoryRepositoryProvider.overrideWithValue(_FakeCategoryRepo(store)),
      accountRepositoryProvider.overrideWithValue(_FakeAccountRepo(store)),
      transactionRepositoryProvider
          .overrideWithValue(_FakeTransactionRepo(store)),
      creditCardRepositoryProvider
          .overrideWithValue(_FakeCreditCardRepo(store)),
      recurringRepositoryProvider.overrideWithValue(_FakeRecurringRepo(store)),
      notificationRepositoryProvider
          .overrideWithValue(_FakeNotificationRepo(store)),
      notificationServiceProvider.overrideWithValue(
        NotificationService(const FirebaseBootstrapState.awaitingConfiguration()),
      ),
    ],
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await initializeDateFormatting('en_US');
  });

  group('RecurringScheduleCalculator', () {
    test('supports all 9 frequencies and clamps day-31 without drift', () {
      final now = DateTime(2026, 1, 31);
      final monthly = RecurringRuleEntity(
        id: 'rec_m',
        description: 'Aluguel',
        kind: RecurringKind.expense,
        amountCents: 180000,
        categoryId: 'cat_exp_housing',
        accountId: 'acc_1',
        frequency: RecurringFrequency.monthly,
        startDate: now,
        createdAt: now,
        updatedAt: now,
      );

      final monthlySpecs = RecurringScheduleCalculator.computeOccurrencesInWindow(
        rule: monthly,
        referenceDate: DateTime(2026, 1, 15),
        horizonEndOverride: DateTime(2026, 4, 30),
      );
      expect(
        monthlySpecs.map((e) => e.dateKey).toList(),
        ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30'],
      );
      expect(monthlySpecs.first.transactionDocId, 'rec_rec_m_2026-01-31');

      final biweekly = RecurringScheduleCalculator.dateAtOccurrenceIndex(
        anchorStartDate: DateTime(2026, 11, 1),
        occurrenceIndex: 2,
        frequency: RecurringFrequency.biweekly,
      );
      expect(biweekly, DateTime(2026, 11, 29));

      final quarterly = RecurringScheduleCalculator.dateAtOccurrenceIndex(
        anchorStartDate: DateTime(2026, 1, 15),
        occurrenceIndex: 1,
        frequency: RecurringFrequency.quarterly,
      );
      expect(quarterly, DateTime(2026, 4, 15));

      final semiannual = RecurringScheduleCalculator.dateAtOccurrenceIndex(
        anchorStartDate: DateTime(2026, 1, 15),
        occurrenceIndex: 1,
        frequency: RecurringFrequency.semiannual,
      );
      expect(semiannual, DateTime(2026, 7, 15));

      final annual = RecurringScheduleCalculator.dateAtOccurrenceIndex(
        anchorStartDate: DateTime(2024, 2, 29),
        occurrenceIndex: 1,
        frequency: RecurringFrequency.annual,
      );
      expect(annual, DateTime(2025, 2, 28));

      final custom = RecurringScheduleCalculator.dateAtOccurrenceIndex(
        anchorStartDate: DateTime(2026, 11, 1),
        occurrenceIndex: 3,
        frequency: RecurringFrequency.custom,
        customIntervalDays: 10,
      );
      expect(custom, DateTime(2026, 11, 31)); // rolls to Dec 1
    });

    test('honors skipped keys, endDate, paused and canceled status', () {
      final now = DateTime(2026, 11, 1);
      final base = RecurringRuleEntity(
        id: 'rec_sub',
        description: 'Assinatura',
        kind: RecurringKind.expense,
        amountCents: 4990,
        categoryId: 'cat_exp_other',
        accountId: 'acc_1',
        frequency: RecurringFrequency.monthly,
        startDate: now,
        endDate: DateTime(2026, 12, 15),
        skippedOccurrenceKeys: const ['rec_sub_2026-11-01'],
        createdAt: now,
        updatedAt: now,
      );

      final activeSpecs =
          RecurringScheduleCalculator.computeOccurrencesInWindow(
        rule: base,
        referenceDate: DateTime(2026, 11, 18),
      );
      expect(activeSpecs.map((e) => e.dateKey).toList(), ['2026-12-01']);

      final pausedSpecs =
          RecurringScheduleCalculator.computeOccurrencesInWindow(
        rule: base.copyWith(status: RecurringStatus.paused),
        referenceDate: DateTime(2026, 11, 18),
      );
      expect(pausedSpecs, isEmpty);

      final canceledSpecs =
          RecurringScheduleCalculator.computeOccurrencesInWindow(
        rule: base.copyWith(status: RecurringStatus.canceled),
        referenceDate: DateTime(2026, 11, 18),
      );
      expect(canceledSpecs, isEmpty);
    });

    test('parseDateKeyFromOccurrenceKey and isDateOnRuleSchedule validate dates accurately', () {
      final now = DateTime(2026, 1, 31);
      final monthly = RecurringRuleEntity(
        id: 'rec_netflix',
        description: 'Netflix',
        kind: RecurringKind.expense,
        amountCents: 5190,
        categoryId: 'cat_exp_other',
        cardId: 'card_ourocard',
        frequency: RecurringFrequency.monthly,
        startDate: now,
        endDate: DateTime(2026, 4, 30),
        skippedOccurrenceKeys: const ['rec_netflix_2026-03-31'],
        createdAt: now,
        updatedAt: now,
      );

      expect(
        RecurringScheduleCalculator.parseDateKeyFromOccurrenceKey(
          'rec_netflix',
          'rec_netflix_2026-02-28',
        ),
        DateTime(2026, 2, 28),
      );
      expect(
        RecurringScheduleCalculator.parseDateKeyFromOccurrenceKey(
          'rec_netflix',
          'other_2026-02-28',
        ),
        isNull,
      );

      expect(
        RecurringScheduleCalculator.isDateOnRuleSchedule(
          monthly,
          DateTime(2026, 2, 28),
        ),
        isTrue,
      );
      expect(
        RecurringScheduleCalculator.isDateOnRuleSchedule(
          monthly,
          DateTime(2026, 2, 27),
        ),
        isFalse,
      );
      expect(
        RecurringScheduleCalculator.isDateOnRuleSchedule(
          monthly,
          DateTime(2026, 3, 31),
        ),
        isFalse, // skipped
      );
      expect(
        RecurringScheduleCalculator.isDateOnRuleSchedule(
          monthly,
          DateTime(2026, 5, 31),
        ),
        isFalse, // past endDate
      );
    });

    test('planReconciliationForRuleUpdate removes orphan occurrences and updates valid pending ones while preserving settled/paid history', () {
      final created = DateTime(2026, 11, 29);
      final oldRule = RecurringRuleEntity(
        id: 'rec_netflix',
        description: 'Netflix',
        kind: RecurringKind.expense,
        amountCents: 2590,
        categoryId: 'cat_exp_services',
        cardId: 'card_nubank',
        frequency: RecurringFrequency.monthly,
        startDate: DateTime(2026, 11, 29),
        createdAt: created,
        updatedAt: created,
      );
      final updatedRule = oldRule.copyWith(
        amountCents: 5190,
        cardId: 'card_ourocard',
        startDate: DateTime(2026, 11, 19),
      );

      final existing = [
        TransactionEntity(
          id: 'rec_rec_netflix_2026-10-29',
          kind: TransactionKind.cardPurchase,
          description: 'Netflix',
          amountCents: 2590,
          categoryId: 'cat_exp_services',
          cardId: 'card_nubank',
          invoiceId: 'card_nubank_2026_11', // paid invoice -> keep
          recurringId: 'rec_netflix',
          occurrenceKey: 'rec_netflix_2026-10-29',
          competencyDate: DateTime(2026, 10, 29),
          status: TransactionStatus.pending,
          createdAt: created,
          updatedAt: created,
        ),
        TransactionEntity(
          id: 'rec_rec_netflix_2026-11-29',
          kind: TransactionKind.cardPurchase,
          description: 'Netflix',
          amountCents: 2590,
          categoryId: 'cat_exp_services',
          cardId: 'card_nubank',
          invoiceId: 'card_nubank_2026_12',
          recurringId: 'rec_netflix',
          occurrenceKey: 'rec_netflix_2026-11-29',
          competencyDate: DateTime(2026, 11, 29),
          status: TransactionStatus.pending,
          createdAt: created,
          updatedAt: created,
        ),
        TransactionEntity(
          id: 'rec_rec_netflix_2026-12-29',
          kind: TransactionKind.cardPurchase,
          description: 'Netflix',
          amountCents: 2590,
          categoryId: 'cat_exp_services',
          cardId: 'card_nubank',
          invoiceId: 'card_nubank_2027_01',
          recurringId: 'rec_netflix',
          occurrenceKey: 'rec_netflix_2026-12-29',
          competencyDate: DateTime(2026, 12, 29),
          status: TransactionStatus.pending,
          createdAt: created,
          updatedAt: created,
        ),
      ];

      final plan = RecurringScheduleCalculator.planReconciliationForRuleUpdate(
        oldRule: oldRule,
        updatedRule: updatedRule,
        existingOccurrences: existing,
        paidInvoiceIds: const {'card_nubank_2026_11'},
      );
      expect(
        plan.toDelete.map((e) => e.id).toList(),
        ['rec_rec_netflix_2026-11-29', 'rec_rec_netflix_2026-12-29'],
      );
      expect(plan.toUpdate, isEmpty);

      // Agora mantendo data e cartão, mas alterando valor e descrição de regra variável:
      final variableOld = oldRule.copyWith(isVariableAmount: true);
      final variableNew = variableOld.copyWith(
        description: 'Netflix Família',
        amountCents: 5190,
      );
      final varPlan = RecurringScheduleCalculator.planReconciliationForRuleUpdate(
        oldRule: variableOld,
        updatedRule: variableNew,
        existingOccurrences: [
          existing[1], // 2590 (não editada -> atualiza para 5190 e nova descrição)
          existing[2].copyWith(amountCents: 3990), // editada manualmente -> mantém 3990, atualiza descrição
        ],
      );
      expect(varPlan.toDelete, isEmpty);
      expect(varPlan.toUpdate, hasLength(2));
      expect(varPlan.toUpdate[0].amountCents, 5190);
      expect(varPlan.toUpdate[0].description, 'Netflix Família');
      expect(varPlan.toUpdate[1].amountCents, 3990);
      expect(varPlan.toUpdate[1].description, 'Netflix Família');
    });

    test('planThisAndFollowingDeletion handles active series endDate/cancelation and orphan series cleanly', () {
      final created = DateTime(2026, 11, 19);
      final activeRule = RecurringRuleEntity(
        id: 'rec_netflix',
        description: 'Netflix',
        kind: RecurringKind.expense,
        amountCents: 5190,
        categoryId: 'cat_exp_services',
        cardId: 'card_ourocard',
        frequency: RecurringFrequency.monthly,
        startDate: DateTime(2026, 11, 19),
        status: RecurringStatus.active,
        createdAt: created,
        updatedAt: created,
      );

      final occNov = TransactionEntity(
        id: 'rec_rec_netflix_2026-11-19',
        kind: TransactionKind.cardPurchase,
        description: 'Netflix',
        amountCents: 5190,
        categoryId: 'cat_exp_services',
        cardId: 'card_ourocard',
        invoiceId: 'card_ourocard_2026_12',
        recurringId: 'rec_netflix',
        occurrenceKey: 'rec_netflix_2026-11-19',
        competencyDate: DateTime(2026, 11, 19),
        status: TransactionStatus.pending,
        createdAt: created,
        updatedAt: created,
      );
      final occDec = occNov.copyWith(
        id: 'rec_rec_netflix_2026-12-19',
        invoiceId: 'card_ourocard_2027_01',
        occurrenceKey: 'rec_netflix_2026-12-19',
        competencyDate: DateTime(2026, 12, 19),
      );
      final occJan = occNov.copyWith(
        id: 'rec_rec_netflix_2027-01-19',
        invoiceId: 'card_ourocard_2027_02',
        occurrenceKey: 'rec_netflix_2027-01-19',
        competencyDate: DateTime(2027, 1, 19),
      );
      final occFeb = occNov.copyWith(
        id: 'rec_rec_netflix_2027-02-19',
        invoiceId: 'card_ourocard_2027_03',
        occurrenceKey: 'rec_netflix_2027-02-19',
        competencyDate: DateTime(2027, 2, 19),
      );

      // 1. Em 20/12/2026, excluir 19/01/2027 e próximas: não há mais datas futuras (>= 20/12 e <= 18/01), então encerra em 18/01 e cancela.
      final cancelPlan = RecurringScheduleCalculator.planThisAndFollowingDeletion(
        rule: activeRule,
        targetOccurrence: occJan,
        allRuleOccurrences: [occNov, occDec, occJan, occFeb],
        referenceDate: DateTime(2026, 12, 20),
      );
      expect(
        cancelPlan.toDelete.map((e) => e.id).toList(),
        ['rec_rec_netflix_2027-01-19', 'rec_rec_netflix_2027-02-19'],
      );
      expect(cancelPlan.updatedRule?.endDate, DateTime(2027, 1, 18));
      expect(cancelPlan.updatedRule?.status, RecurringStatus.canceled);

      // 2. Em 20/12/2026, excluir 19/02/2027 e próximas: 19/01 ainda está no futuro, então mantém ativa com endDate = 18/02/2027.
      final truncatePlan =
          RecurringScheduleCalculator.planThisAndFollowingDeletion(
        rule: activeRule,
        targetOccurrence: occFeb,
        allRuleOccurrences: [occNov, occDec, occJan, occFeb],
        referenceDate: DateTime(2026, 12, 20),
      );
      expect(
        truncatePlan.toDelete.map((e) => e.id).toList(),
        ['rec_rec_netflix_2027-02-19'],
      );
      expect(truncatePlan.updatedRule?.endDate, DateTime(2027, 2, 18));
      expect(truncatePlan.updatedRule?.status, RecurringStatus.active);

      // 3. Série órfã antiga (Nubank dia 29) excluída com "esta e as próximas" não cancela a série Ourocard dia 19.
      final orphanNov = TransactionEntity(
        id: 'rec_rec_netflix_2026-11-29',
        kind: TransactionKind.cardPurchase,
        description: 'Netflix',
        amountCents: 2590,
        categoryId: 'cat_exp_services',
        cardId: 'card_nubank',
        invoiceId: 'card_nubank_2026_12',
        recurringId: 'rec_netflix',
        occurrenceKey: 'rec_netflix_2026-11-29',
        competencyDate: DateTime(2026, 11, 29),
        status: TransactionStatus.pending,
        createdAt: created,
        updatedAt: created,
      );
      final orphanDec = orphanNov.copyWith(
        id: 'rec_rec_netflix_2026-12-29',
        invoiceId: 'card_nubank_2027_01',
        occurrenceKey: 'rec_netflix_2026-12-29',
        competencyDate: DateTime(2026, 12, 29),
      );
      final orphanPlan =
          RecurringScheduleCalculator.planThisAndFollowingDeletion(
        rule: activeRule,
        targetOccurrence: orphanNov,
        allRuleOccurrences: [orphanNov, orphanDec, occDec, occJan],
        referenceDate: DateTime(2026, 12, 20),
      );
      expect(
        orphanPlan.toDelete.map((e) => e.id).toList(),
        ['rec_rec_netflix_2026-11-29', 'rec_rec_netflix_2026-12-29'],
      );
      expect(orphanPlan.updatedRule?.status, RecurringStatus.active);
      expect(orphanPlan.updatedRule?.endDate, isNull);
    });
  });

  group('NotificationEvaluationService', () {
    test('evaluates overdue, upcoming, expected income, invoices and budgets with lead days', () {
      final now = DateTime(2026, 11, 18);
      final alerts = NotificationEvaluationService.evaluateSystemAlerts(
        transactions: [
          TransactionEntity(
            id: 'tx_1',
            kind: TransactionKind.expense,
            description: 'Internet',
            amountCents: 12000,
            categoryId: 'c1',
            accountId: 'a1',
            competencyDate: DateTime(2026, 11, 15),
            dueDate: DateTime(2026, 11, 15),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'tx_2',
            kind: TransactionKind.expense,
            description: 'Energia',
            amountCents: 21500,
            categoryId: 'c1',
            accountId: 'a1',
            competencyDate: DateTime(2026, 11, 21),
            dueDate: DateTime(2026, 11, 21),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'tx_3',
            kind: TransactionKind.expense,
            description: 'IPTU',
            amountCents: 50000,
            categoryId: 'c1',
            accountId: 'a1',
            competencyDate: DateTime(2026, 11, 25),
            dueDate: DateTime(2026, 11, 25),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'tx_4',
            kind: TransactionKind.income,
            description: 'Salário',
            amountCents: 600000,
            categoryId: 'c2',
            accountId: 'a1',
            competencyDate: DateTime(2026, 11, 20),
            dueDate: DateTime(2026, 11, 20),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        invoices: [
          InvoiceEntity(
            id: 'card_1_2026_11',
            cardId: 'card_1',
            referenceYear: 2026,
            referenceMonth: 11,
            closingDate: DateTime(2026, 11, 10),
            dueDate: DateTime(2026, 11, 20),
            totalAmountCents: 150000,
            paidAmountCents: 0,
            status: InvoiceStatus.closed,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        cardsById: {
          'card_1': CreditCardEntity(
            id: 'card_1',
            name: 'Nubank',
            institution: 'Nubank',
            brand: CardBrand.mastercard,
            totalLimitCents: 500000,
            usedLimitCents: 150000,
            closingDay: 10,
            dueDay: 20,
            colorHex: '#7C3AED',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        },
        budgets: const [
          BudgetAlertEvaluationInput(
            budgetId: 'b_food',
            categoryName: 'Alimentação',
            year: 2026,
            month: 11,
            limitCents: 100000,
            spentCents: 85000,
          ),
          BudgetAlertEvaluationInput(
            budgetId: 'b_leisure',
            categoryName: 'Lazer',
            year: 2026,
            month: 11,
            limitCents: 40000,
            spentCents: 48000,
          ),
        ],
        reminderDaysBefore: 3,
        notificationsEnabled: true,
        referenceDate: now,
      );

      expect(
        alerts.map((a) => a.type).toSet(),
        {
          NotificationType.overduePayable,
          NotificationType.upcomingPayable,
          NotificationType.expectedIncome,
          NotificationType.invoiceDue,
          NotificationType.budgetWarning,
          NotificationType.budgetExceeded,
        },
      );
      expect(alerts.any((a) => a.referenceId == 'tx_3'), isFalse);

      // Com antecedência de 10 dias, tx_3 (dia 25) passa a aparecer.
      final alertsWith10Days =
          NotificationEvaluationService.evaluateSystemAlerts(
        transactions: [
          TransactionEntity(
            id: 'tx_3',
            kind: TransactionKind.expense,
            description: 'IPTU',
            amountCents: 50000,
            categoryId: 'c1',
            accountId: 'a1',
            competencyDate: DateTime(2026, 11, 25),
            dueDate: DateTime(2026, 11, 25),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        invoices: const [],
        cardsById: const {},
        reminderDaysBefore: 10,
        notificationsEnabled: true,
        referenceDate: now,
      );
      expect(alertsWith10Days.single.referenceId, 'tx_3');

      final disabled = NotificationEvaluationService.evaluateSystemAlerts(
        transactions: const [],
        invoices: const [],
        cardsById: const {},
        budgets: const [
          BudgetAlertEvaluationInput(
            budgetId: 'b_food',
            categoryName: 'Alimentação',
            year: 2026,
            month: 11,
            limitCents: 100000,
            spentCents: 120000,
          ),
        ],
        reminderDaysBefore: 3,
        notificationsEnabled: false,
        referenceDate: now,
      );
      expect(disabled, isEmpty);
    });
  });

  group('Stage 4 Controllers (Idempotency, Lifecycle & Notifications)', () {
    test('RecurringController generates idempotently without duplication and supports card occurrence edits', () async {
      final now = DateTime(2026, 11, 1);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..accounts.add(
          AccountEntity(
            id: 'acc_1',
            name: 'Conta Corrente',
            institution: 'Inter',
            type: AccountType.checking,
            initialBalanceCents: 200000,
            currentBalanceCents: 200000,
            colorHex: '#0F766E',
            iconName: 'account_balance',
            openedAt: now,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        )
        ..cards.add(
          CreditCardEntity(
            id: 'card_1',
            name: 'Nubank',
            institution: 'Nubank',
            brand: CardBrand.mastercard,
            totalLimitCents: 500000,
            usedLimitCents: 0,
            closingDay: 10,
            dueDay: 17,
            paymentAccountId: 'acc_1',
            colorHex: '#7C3AED',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
      addTearDown(store.dispose);

      final container = _makeStage4Container(store);
      addTearDown(container.dispose);

      final recController =
          container.read(recurringControllerProvider.notifier);

      final ok = await recController.saveRule(
        kind: RecurringKind.expense,
        description: 'Streaming Plus',
        amountCents: 4990,
        isVariableAmount: true,
        categoryId: 'cat_exp_other',
        cardId: 'card_1',
        frequency: RecurringFrequency.monthly,
        startDate: DateTime(2026, 11, 1),
      );
      expect(ok, isTrue);

      final initialTxCount = store.transactions.length;
      expect(initialTxCount, greaterThan(0));
      final initialUsedLimit = store.cards.single.usedLimitCents;
      expect(initialUsedLimit, initialTxCount * 4990);

      // Nova sincronização no mesmo período não gera duplicados.
      final createdOnSecondRun = await recController.syncNow(
        referenceDate: DateTime(2026, 11, 1),
      );
      expect(createdOnSecondRun, 0);
      expect(store.transactions.length, initialTxCount);

      // Edição individual de uma única ocorrência no cartão ajusta apenas aquela fatura e limite.
      final firstOccurrence = store.transactions.first;
      final edited = await recController.updateSingleCardOccurrence(
        transactionId: firstOccurrence.id,
        description: 'Streaming Plus (Promo)',
        amountCents: 2990,
      );
      expect(edited, isTrue);
      expect(
        store.cards.single.usedLimitCents,
        initialUsedLimit - 2000,
      );

      // Pausar e depois retomar mantém consistência.
      await recController.setStatus(
        ruleId: store.rules.single.id,
        status: RecurringStatus.paused,
      );
      expect(store.rules.single.status, RecurringStatus.paused);
    });

    test('Editing rule date, card and amount removes old orphaned occurrences and recreates target occurrences cleanly', () async {
      final now = DateTime.now();
      final day29 = DateTime(now.year, now.month, 29);
      final day19 = DateTime(now.year, now.month, 19);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..cards.addAll([
          CreditCardEntity(
            id: 'card_nubank',
            name: 'Nubank',
            institution: 'Nubank',
            brand: CardBrand.mastercard,
            totalLimitCents: 500000,
            usedLimitCents: 0,
            closingDay: 25,
            dueDay: 1,
            colorHex: '#7C3AED',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
          CreditCardEntity(
            id: 'card_ourocard',
            name: 'Ourocard',
            institution: 'BB',
            brand: CardBrand.visa,
            totalLimitCents: 500000,
            usedLimitCents: 0,
            closingDay: 17,
            dueDay: 28,
            colorHex: '#F59E0B',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      addTearDown(store.dispose);

      final container = _makeStage4Container(store);
      addTearDown(container.dispose);

      final recController =
          container.read(recurringControllerProvider.notifier);

      expect(
        await recController.saveRule(
          kind: RecurringKind.expense,
          description: 'Netflix',
          amountCents: 2590,
          isVariableAmount: false,
          categoryId: 'cat_exp_services',
          cardId: 'card_nubank',
          frequency: RecurringFrequency.monthly,
          startDate: day29,
        ),
        isTrue,
      );

      final oldOccurrencesCount = store.transactions.length;
      expect(oldOccurrencesCount, greaterThan(0));
      expect(store.cards.firstWhere((c) => c.id == 'card_nubank').usedLimitCents,
          oldOccurrencesCount * 2590);

      final existingRule = store.rules.single;
      expect(
        await recController.saveRule(
          existing: existingRule,
          kind: RecurringKind.expense,
          description: 'Netflix',
          amountCents: 5190,
          isVariableAmount: false,
          categoryId: 'cat_exp_services',
          cardId: 'card_ourocard',
          frequency: RecurringFrequency.monthly,
          startDate: day19,
        ),
        isTrue,
      );

      expect(store.transactions.any((t) => t.cardId == 'card_nubank'), isFalse);
      expect(
        store.cards.firstWhere((c) => c.id == 'card_nubank').usedLimitCents,
        0,
      );
      expect(store.transactions, isNotEmpty);
      expect(
        store.transactions.every(
          (t) => t.cardId == 'card_ourocard' && t.amountCents == 5190,
        ),
        isTrue,
      );
      expect(
        store.cards.firstWhere((c) => c.id == 'card_ourocard').usedLimitCents,
        store.transactions.length * 5190,
      );
    });

    test('RecurringController.deleteOccurrence supports onlyThis and thisAndFollowing scopes', () async {
      final now = DateTime.now();
      final startDay = DateTime(now.year, now.month, 10);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..cards.add(
          CreditCardEntity(
            id: 'card_1',
            name: 'Ourocard',
            institution: 'BB',
            brand: CardBrand.visa,
            totalLimitCents: 500000,
            usedLimitCents: 0,
            closingDay: 5,
            dueDay: 15,
            colorHex: '#F59E0B',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
      addTearDown(store.dispose);

      final container = _makeStage4Container(store);
      addTearDown(container.dispose);

      final recController =
          container.read(recurringControllerProvider.notifier);

      expect(
        await recController.saveRule(
          kind: RecurringKind.expense,
          description: 'Assinatura',
          amountCents: 3000,
          isVariableAmount: false,
          categoryId: 'cat_exp_services',
          cardId: 'card_1',
          frequency: RecurringFrequency.monthly,
          startDate: startDay,
        ),
        isTrue,
      );

      final sorted = List<TransactionEntity>.of(store.transactions)
        ..sort((a, b) => a.competencyDate.compareTo(b.competencyDate));
      expect(sorted.length, greaterThanOrEqualTo(3));

      // Exclui apenas a primeira ocorrência
      final first = sorted.first;
      expect(
        await recController.deleteOccurrence(
          occurrence: first,
          scope: RecurringDeletionScope.onlyThis,
        ),
        isTrue,
      );
      expect(store.transactions.any((t) => t.id == first.id), isFalse);
      expect(store.rules.single.status, RecurringStatus.active);
      expect(store.rules.single.skippedOccurrenceKeys, contains(first.occurrenceKey));

      // Exclui a segunda ocorrência e todas as próximas
      final second = sorted[1];
      expect(
        await recController.deleteOccurrence(
          occurrence: second,
          scope: RecurringDeletionScope.thisAndFollowing,
        ),
        isTrue,
      );
      expect(store.transactions, isEmpty);
      expect(store.cards.single.usedLimitCents, 0);
      expect(store.invoices, isEmpty);
      expect(store.rules.single.status, RecurringStatus.canceled);
    });

    test('NotificationController syncs alerts idempotently and preserves read state', () async {
      final now = DateTime.now();
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..transactions.add(
          TransactionEntity(
            id: 'tx_due',
            kind: TransactionKind.expense,
            description: 'Luz',
            amountCents: 18500,
            categoryId: 'cat_exp_housing',
            accountId: 'acc_1',
            competencyDate: now.add(const Duration(days: 1)),
            dueDate: now.add(const Duration(days: 1)),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        );
      addTearDown(store.dispose);

      final container = _makeStage4Container(store);
      addTearDown(container.dispose);

      // Garante leitura dos streams antes do controller rodar.
      container.read(transactionsStreamProvider);
      container.read(userProfileProvider);
      await Future<void>.delayed(Duration.zero);

      final notifController =
          container.read(notificationControllerProvider.notifier);
      final firstSync = await notifController.syncAlerts(referenceDate: now);
      expect(firstSync, 1);
      expect(store.notifications.single.isRead, isFalse);

      // Usuário marca alerta como lido.
      await notifController.toggleRead(
        notificationId: store.notifications.single.id,
        isRead: true,
      );
      expect(store.notifications.single.isRead, isTrue);

      // Re-sincronizar não duplica nem reseta o flag `isRead`.
      final secondSync = await notifController.syncAlerts(referenceDate: now);
      expect(secondSync, 0);
      expect(store.notifications.length, 1);
      expect(store.notifications.single.isRead, isTrue);

      final customOk = await notifController.createCustomReminder(
        title: 'Conferir fatura',
        body: 'Revisar assinaturas mensais',
        scheduledFor: now.add(const Duration(days: 2)),
      );
      expect(customOk, isTrue);
      expect(store.notifications.length, 2);
    });
  });

  group('Stage 4 Widget Tests (Desktop + 360x780 Mobile)', () {
    Widget wrapMobile(Widget child, _Stage4Store store) {
      return ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Conectado',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          currentAuthUserProvider.overrideWithValue(_FakeAuthRepo.user),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepo(store)),
          categoryRepositoryProvider
              .overrideWithValue(_FakeCategoryRepo(store)),
          accountRepositoryProvider.overrideWithValue(_FakeAccountRepo(store)),
          transactionRepositoryProvider
              .overrideWithValue(_FakeTransactionRepo(store)),
          creditCardRepositoryProvider
              .overrideWithValue(_FakeCreditCardRepo(store)),
          recurringRepositoryProvider
              .overrideWithValue(_FakeRecurringRepo(store)),
          notificationRepositoryProvider
              .overrideWithValue(_FakeNotificationRepo(store)),
          notificationServiceProvider.overrideWithValue(
            NotificationService(
              const FirebaseBootstrapState.awaitingConfiguration(),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets(
        'RecurringPage, NotificationsPage and forms render cleanly at 360x780 without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 11, 18);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..accounts.add(
          AccountEntity(
            id: 'acc_1',
            name: 'Nubank Conta Principal',
            institution: 'Nubank',
            type: AccountType.checking,
            initialBalanceCents: 200000,
            currentBalanceCents: 200000,
            colorHex: '#0F766E',
            iconName: 'account_balance',
            openedAt: now,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        )
        ..rules.add(
          RecurringRuleEntity(
            id: 'rec_1',
            description: 'Internet Fibra Residencial',
            kind: RecurringKind.expense,
            amountCents: 12990,
            isVariableAmount: true,
            categoryId: 'cat_exp_housing',
            accountId: 'acc_1',
            frequency: RecurringFrequency.monthly,
            startDate: now,
            status: RecurringStatus.active,
            createdAt: now,
            updatedAt: now,
          ),
        )
        ..notifications.add(
          AppNotificationEntity(
            id: 'notif_1',
            title: 'Conta a vencer: Energia',
            body: 'Vence amanhã (19/11/2026) • Valor R\$ 215,00.',
            type: NotificationType.upcomingPayable,
            referenceId: 'tx_energy',
            scheduledFor: now.add(const Duration(days: 1)),
            isRead: false,
            isCustom: false,
            createdAt: now,
            updatedAt: now,
          ),
        );
      addTearDown(store.dispose);

      // 1. RecurringRuleFormDialog em 360x780
      await tester.pumpWidget(
        wrapMobile(const RecurringRuleFormDialog(), store),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nova conta recorrente'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. RecurringPage em 360x780
      await tester.pumpWidget(wrapMobile(const RecurringPage(), store));
      await tester.pumpAndSettle();
      expect(find.text('Contas Recorrentes'), findsOneWidget);
      expect(find.text('Internet Fibra Residencial'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3. CustomReminderDialog em 360x780
      await tester.pumpWidget(
        wrapMobile(const CustomReminderDialog(), store),
      );
      await tester.pumpAndSettle();
      expect(find.text('Novo lembrete personalizado'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 4. NotificationsPage em 360x780
      await tester.pumpWidget(wrapMobile(const NotificationsPage(), store));
      await tester.pumpAndSettle();
      expect(find.text('Notificações e Alertas'), findsOneWidget);
      expect(find.text('Conta a vencer: Energia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'RecurringPage supports deleting individual occurrence directly with confirmation and hides delete for paid invoice',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 20);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..cards.addAll([
          CreditCardEntity(
            id: 'card_ouro',
            name: 'Ourocard',
            institution: 'BB',
            brand: CardBrand.visa,
            totalLimitCents: 500000,
            usedLimitCents: 10380,
            closingDay: 17,
            dueDay: 28,
            colorHex: '#F59E0B',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
          CreditCardEntity(
            id: 'card_nu',
            name: 'Nubank',
            institution: 'Nubank',
            brand: CardBrand.mastercard,
            totalLimitCents: 500000,
            usedLimitCents: 2590,
            closingDay: 25,
            dueDay: 1,
            colorHex: '#7C3AED',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        ])
        ..invoices.addAll([
          InvoiceEntity(
            id: 'card_ouro_2026_12',
            cardId: 'card_ouro',
            referenceYear: 2026,
            referenceMonth: 12,
            closingDate: DateTime(2026, 12, 17),
            dueDate: DateTime(2026, 12, 28),
            totalAmountCents: 5190,
            paidAmountCents: 5190,
            status: InvoiceStatus.paid,
            createdAt: now,
            updatedAt: now,
          ),
          InvoiceEntity(
            id: 'card_nu_2027_01',
            cardId: 'card_nu',
            referenceYear: 2027,
            referenceMonth: 1,
            closingDate: DateTime(2026, 12, 25),
            dueDate: DateTime(2027, 1, 1),
            totalAmountCents: 2590,
            paidAmountCents: 0,
            status: InvoiceStatus.open,
            createdAt: now,
            updatedAt: now,
          ),
        ])
        ..rules.add(
          RecurringRuleEntity(
            id: 'rec_netflix',
            description: 'Netflix',
            kind: RecurringKind.expense,
            amountCents: 5190,
            categoryId: 'cat_exp_services',
            cardId: 'card_ouro',
            frequency: RecurringFrequency.monthly,
            startDate: DateTime(2026, 11, 19),
            status: RecurringStatus.active,
            createdAt: now,
            updatedAt: now,
          ),
        )
        ..transactions.addAll([
          TransactionEntity(
            id: 'rec_rec_netflix_2026-11-19',
            kind: TransactionKind.cardPurchase,
            description: 'Netflix',
            amountCents: 5190,
            categoryId: 'cat_exp_services',
            cardId: 'card_ouro',
            invoiceId: 'card_ouro_2026_12',
            recurringId: 'rec_netflix',
            occurrenceKey: 'rec_netflix_2026-11-19',
            competencyDate: DateTime(2026, 11, 19),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'rec_rec_netflix_2026-12-29',
            kind: TransactionKind.cardPurchase,
            description: 'Netflix',
            amountCents: 2590,
            categoryId: 'cat_exp_services',
            cardId: 'card_nu',
            invoiceId: 'card_nu_2027_01',
            recurringId: 'rec_netflix',
            occurrenceKey: 'rec_netflix_2026-12-29',
            competencyDate: DateTime(2026, 12, 29),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      addTearDown(store.dispose);

      await tester.pumpWidget(wrapMobile(const RecurringPage(), store));
      await tester.pumpAndSettle();

      // Expande a regra Netflix
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Mostra etiqueta diferenciadora para ocorrência em cartão diferente da regra
      expect(find.text('Cartão: Nubank'), findsOneWidget);

      // Apenas a ocorrência em fatura aberta exibe o botão de excluir
      final deleteBtn = find.byTooltip('Excluir ocorrência');
      expect(deleteBtn, findsOneWidget);

      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      expect(find.text('Excluir ocorrência'), findsOneWidget);
      expect(find.text('Excluir somente esta'), findsOneWidget);
      expect(find.text('Excluir esta e as próximas'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Excluir somente esta'));
      await tester.pumpAndSettle();

      expect(
        store.transactions.any((t) => t.id == 'rec_rec_netflix_2026-12-29'),
        isFalse,
      );
      expect(
        store.rules.single.skippedOccurrenceKeys,
        contains('rec_netflix_2026-12-29'),
      );
      expect(
        store.cards.firstWhere((c) => c.id == 'card_nu').usedLimitCents,
        0,
      );
      expect(
        store.invoices.any((i) => i.id == 'card_nu_2027_01'),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'RecurringPage supports "Excluir esta e as próximas" for orphan series without canceling current rule',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 20);
      final store = _Stage4Store()
        ..categories.addAll(DefaultCategories.build(now))
        ..cards.addAll([
          CreditCardEntity(
            id: 'card_ouro',
            name: 'Ourocard',
            institution: 'BB',
            brand: CardBrand.visa,
            totalLimitCents: 500000,
            usedLimitCents: 5190,
            closingDay: 17,
            dueDay: 28,
            colorHex: '#F59E0B',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
          CreditCardEntity(
            id: 'card_nu',
            name: 'Nubank',
            institution: 'Nubank',
            brand: CardBrand.mastercard,
            totalLimitCents: 500000,
            usedLimitCents: 5180,
            closingDay: 25,
            dueDay: 1,
            colorHex: '#7C3AED',
            defaultInstallments: 1,
            isActive: true,
            createdAt: now,
            updatedAt: now,
          ),
        ])
        ..invoices.addAll([
          InvoiceEntity(
            id: 'card_ouro_2027_01',
            cardId: 'card_ouro',
            referenceYear: 2027,
            referenceMonth: 1,
            closingDate: DateTime(2027, 1, 17),
            dueDate: DateTime(2027, 1, 28),
            totalAmountCents: 5190,
            paidAmountCents: 0,
            status: InvoiceStatus.open,
            createdAt: now,
            updatedAt: now,
          ),
          InvoiceEntity(
            id: 'card_nu_2026_12',
            cardId: 'card_nu',
            referenceYear: 2026,
            referenceMonth: 12,
            closingDate: DateTime(2026, 12, 25),
            dueDate: DateTime(2027, 1, 1),
            totalAmountCents: 2590,
            paidAmountCents: 0,
            status: InvoiceStatus.open,
            createdAt: now,
            updatedAt: now,
          ),
          InvoiceEntity(
            id: 'card_nu_2027_01',
            cardId: 'card_nu',
            referenceYear: 2027,
            referenceMonth: 1,
            closingDate: DateTime(2027, 1, 25),
            dueDate: DateTime(2027, 2, 1),
            totalAmountCents: 2590,
            paidAmountCents: 0,
            status: InvoiceStatus.open,
            createdAt: now,
            updatedAt: now,
          ),
        ])
        ..rules.add(
          RecurringRuleEntity(
            id: 'rec_netflix',
            description: 'Netflix',
            kind: RecurringKind.expense,
            amountCents: 5190,
            categoryId: 'cat_exp_services',
            cardId: 'card_ouro',
            frequency: RecurringFrequency.monthly,
            startDate: DateTime(2026, 12, 19),
            status: RecurringStatus.active,
            createdAt: now,
            updatedAt: now,
          ),
        )
        ..transactions.addAll([
          TransactionEntity(
            id: 'rec_rec_netflix_2026-11-29',
            kind: TransactionKind.cardPurchase,
            description: 'Netflix',
            amountCents: 2590,
            categoryId: 'cat_exp_services',
            cardId: 'card_nu',
            invoiceId: 'card_nu_2026_12',
            recurringId: 'rec_netflix',
            occurrenceKey: 'rec_netflix_2026-11-29',
            competencyDate: DateTime(2026, 11, 29),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'rec_rec_netflix_2026-12-19',
            kind: TransactionKind.cardPurchase,
            description: 'Netflix',
            amountCents: 5190,
            categoryId: 'cat_exp_services',
            cardId: 'card_ouro',
            invoiceId: 'card_ouro_2027_01',
            recurringId: 'rec_netflix',
            occurrenceKey: 'rec_netflix_2026-12-19',
            competencyDate: DateTime(2026, 12, 19),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
          TransactionEntity(
            id: 'rec_rec_netflix_2026-12-29',
            kind: TransactionKind.cardPurchase,
            description: 'Netflix',
            amountCents: 2590,
            categoryId: 'cat_exp_services',
            cardId: 'card_nu',
            invoiceId: 'card_nu_2027_01',
            recurringId: 'rec_netflix',
            occurrenceKey: 'rec_netflix_2026-12-29',
            competencyDate: DateTime(2026, 12, 29),
            status: TransactionStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      addTearDown(store.dispose);

      await tester.pumpWidget(wrapMobile(const RecurringPage(), store));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();

      // Ocorrências ordenadas desc: 29/12 (Nubank), 19/12 (Ourocard), 29/11 (Nubank).
      // Clica em excluir na de 29/11 (último botão de excluir da lista).
      final deleteButtons = find.byTooltip('Excluir ocorrência');
      expect(deleteButtons, findsNWidgets(3));
      await tester.ensureVisible(deleteButtons.last);
      await tester.pumpAndSettle();
      await tester.tap(deleteButtons.last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Excluir esta e as próximas'));
      await tester.pumpAndSettle();

      // Removeu 29/11 e 29/12 do Nubank, mas manteve 19/12 e regra ativa no Ourocard.
      expect(store.transactions.length, 1);
      expect(store.transactions.single.id, 'rec_rec_netflix_2026-12-19');
      expect(store.cards.firstWhere((c) => c.id == 'card_nu').usedLimitCents, 0);
      expect(store.cards.firstWhere((c) => c.id == 'card_ouro').usedLimitCents, 5190);
      expect(store.rules.single.status, RecurringStatus.active);
      expect(tester.takeException(), isNull);
    });
  });
}
