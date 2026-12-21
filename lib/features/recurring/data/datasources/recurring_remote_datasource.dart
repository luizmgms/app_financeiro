import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../../../core/constants/firestore_collections.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/attachment_storage_service.dart';
import '../../../../core/utils/firestore_utils.dart';
import '../../../accounts/data/models/account_model.dart';
import '../../../credit_cards/data/models/credit_card_model.dart';
import '../../../credit_cards/data/models/invoice_model.dart';
import '../../../credit_cards/domain/entities/invoice_entity.dart';
import '../../../credit_cards/domain/services/credit_card_cycle_calculator.dart';
import '../../../transactions/data/models/transaction_model.dart';
import '../../../transactions/domain/entities/transaction_attachment.dart';
import '../../../transactions/domain/entities/transaction_entity.dart';
import '../../domain/entities/recurring_rule_entity.dart';
import '../../domain/services/recurring_schedule_calculator.dart';
import '../models/recurring_rule_model.dart';

/// Datasource Cloud Firestore para regras de contas recorrentes e geração
/// idempotente das ocorrências futuras em `transactions` e `invoices`.
class RecurringRemoteDatasource {
  RecurringRemoteDatasource({
    FirebaseFirestore? firestore,
    AttachmentStorageService? attachmentStorage,
  })  : _firestore = firestore,
        _attachmentStorage =
            attachmentStorage ?? FirebaseAttachmentStorageService();

  final FirebaseFirestore? _firestore;
  final AttachmentStorageService _attachmentStorage;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String userId) {
    return _db.collection(FirestoreCollections.users).doc(userId);
  }

  CollectionReference<Map<String, dynamic>> _recurringCollection(
    String userId,
  ) {
    return _userDoc(userId).collection(FirestoreCollections.recurring);
  }

  CollectionReference<Map<String, dynamic>> _transactionsCollection(
    String userId,
  ) {
    return _userDoc(userId).collection(FirestoreCollections.transactions);
  }

  Stream<List<RecurringRuleEntity>> watchRules(String userId) {
    if (_firestore == null && Firebase.apps.isEmpty) {
      return Stream.value(const <RecurringRuleEntity>[]);
    }
    return _recurringCollection(userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(RecurringRuleModel.fromFirestore)
              .toList(growable: false),
        );
  }

  Future<RecurringRuleEntity> createRule({
    required String userId,
    required RecurringRuleEntity rule,
    DateTime? referenceDate,
  }) async {
    final now = DateTime.now();
    final docRef = _recurringCollection(userId).doc();
    final toSave = rule.copyWith(
      id: docRef.id,
      createdAt: now,
      updatedAt: now,
    );

    await docRef.set(RecurringRuleModel.toFirestore(toSave));
    await _generateMissingOccurrencesForRule(
      userId: userId,
      rule: toSave,
      referenceDate: referenceDate ?? now,
    );
    return toSave;
  }

  Future<Map<String, Set<String>>> _fetchInvoiceTransactionIds(
    String userId,
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    final invoiceIds = docs
        .map((doc) => doc.data()['invoiceId'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final map = <String, Set<String>>{};
    if (invoiceIds.isEmpty) return map;

    final results = await Future.wait([
      for (final invId in invoiceIds)
        _transactionsCollection(userId)
            .where('invoiceId', isEqualTo: invId)
            .get()
            .then(
              (snap) => MapEntry(
                invId,
                snap.docs.map((doc) => doc.id).toSet(),
              ),
            ),
    ]);
    map.addEntries(results);
    return map;
  }

  Future<
      ({
        Map<String, DocumentReference<Map<String, dynamic>>> invoiceRefs,
        Map<String, DocumentSnapshot<Map<String, dynamic>>> invoiceSnaps,
        Map<String, DocumentReference<Map<String, dynamic>>> cardRefs,
        Map<String, DocumentSnapshot<Map<String, dynamic>>> cardSnaps,
        Set<String> paidInvoiceIds,
      })> _loadCardAndInvoiceSnapshots({
    required Transaction tx,
    required String userId,
    required Iterable<TransactionEntity> occurrences,
  }) async {
    final invoiceRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    final invoiceSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    final cardRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    final cardSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    final paidInvoiceIds = <String>{};

    for (final item in occurrences) {
      final invId = item.invoiceId;
      if (invId != null &&
          invId.isNotEmpty &&
          !invoiceRefs.containsKey(invId)) {
        final invRef =
            _userDoc(userId).collection(FirestoreCollections.invoices).doc(invId);
        invoiceRefs[invId] = invRef;
        final invSnap = await tx.get(invRef);
        invoiceSnaps[invId] = invSnap;
        if (invSnap.exists &&
            InvoiceModel.fromFirestore(invSnap).status == InvoiceStatus.paid) {
          paidInvoiceIds.add(invId);
        }
      }
      final cId = item.cardId;
      if (cId != null && cId.isNotEmpty && !cardRefs.containsKey(cId)) {
        final cardRef = _userDoc(userId)
            .collection(FirestoreCollections.creditCards)
            .doc(cId);
        cardRefs[cId] = cardRef;
        cardSnaps[cId] = await tx.get(cardRef);
      }
    }

    return (
      invoiceRefs: invoiceRefs,
      invoiceSnaps: invoiceSnaps,
      cardRefs: cardRefs,
      cardSnaps: cardSnaps,
      paidInvoiceIds: paidInvoiceIds,
    );
  }

  void _accumulateCardImpact({
    required TransactionEntity item,
    required int signedDelta,
    required Map<String, int> invoiceDeltaById,
    required Map<String, int> cardDeltaById,
  }) {
    if (signedDelta == 0) return;
    if (item.kind != TransactionKind.cardPurchase &&
        item.kind != TransactionKind.cardRefund) {
      return;
    }
    final invId = item.invoiceId;
    if (invId != null && invId.isNotEmpty) {
      invoiceDeltaById[invId] = (invoiceDeltaById[invId] ?? 0) + signedDelta;
    }
    final cId = item.cardId;
    if (cId != null && cId.isNotEmpty) {
      cardDeltaById[cId] = (cardDeltaById[cId] ?? 0) + signedDelta;
    }
  }

  void _applyCardInvoiceAndLimitWrites({
    required Transaction tx,
    required DateTime now,
    required Map<String, int> invoiceDeltaById,
    required Map<String, int> cardDeltaById,
    required Map<String, DocumentReference<Map<String, dynamic>>> invoiceRefs,
    required Map<String, DocumentSnapshot<Map<String, dynamic>>> invoiceSnaps,
    required Map<String, DocumentReference<Map<String, dynamic>>> cardRefs,
    required Map<String, DocumentSnapshot<Map<String, dynamic>>> cardSnaps,
    required Map<String, Set<String>> invoiceTxsMap,
    required Set<String> deletedIds,
  }) {
    for (final entry in invoiceDeltaById.entries) {
      final invId = entry.key;
      final delta = entry.value;
      final invRef = invoiceRefs[invId];
      final invSnap = invoiceSnaps[invId];
      if (invRef == null || invSnap == null || !invSnap.exists || delta == 0) {
        continue;
      }
      final inv = InvoiceModel.fromFirestore(invSnap);
      final nextTotal = math.max(0, inv.totalAmountCents + delta);
      final remainingTxIds =
          (invoiceTxsMap[invId] ?? const <String>{}).difference(deletedIds);
      if (nextTotal == 0 &&
          inv.paidAmountCents == 0 &&
          remainingTxIds.isEmpty) {
        tx.delete(invRef);
      } else {
        tx.update(invRef, <String, dynamic>{
          'totalAmountCents': nextTotal,
          'updatedAt': FirestoreUtils.toMillisTimestamp(now),
        });
      }
    }

    for (final entry in cardDeltaById.entries) {
      final cId = entry.key;
      final delta = entry.value;
      final cardRef = cardRefs[cId];
      final cardSnap = cardSnaps[cId];
      if (cardRef == null ||
          cardSnap == null ||
          !cardSnap.exists ||
          delta == 0) {
        continue;
      }
      final card = CreditCardModel.fromFirestore(cardSnap);
      final nextUsed = math.max(0, card.usedLimitCents + delta);
      tx.update(cardRef, <String, dynamic>{
        'usedLimitCents': nextUsed,
        'updatedAt': FirestoreUtils.toMillisTimestamp(now),
      });
    }
  }

  Future<void> updateRule({
    required String userId,
    required RecurringRuleEntity rule,
  }) async {
    final now = DateTime.now();
    final updated = rule.copyWith(updatedAt: now);
    final payload = FirestoreUtils.withoutCreatedAt(
      RecurringRuleModel.toFirestore(updated),
    );
    final ruleRef = _recurringCollection(userId).doc(rule.id);

    final existingTxQuery = await _transactionsCollection(userId)
        .where('recurringId', isEqualTo: rule.id)
        .get();
    final invoiceTxsMap =
        await _fetchInvoiceTransactionIds(userId, existingTxQuery.docs);

    await _db.runTransaction<void>((tx) async {
      // 1. TODAS AS LEITURAS ANTES DE QUALQUER ESCRITA.
      final freshRuleSnap = await tx.get(ruleRef);
      if (!freshRuleSnap.exists) {
        throw const ValidationFailure('Recorrência não encontrada.');
      }
      final oldRule = RecurringRuleModel.fromFirestore(freshRuleSnap);

      final existingTxs = <TransactionEntity>[];
      final txRefsById = <String, DocumentReference<Map<String, dynamic>>>{};
      for (final doc in existingTxQuery.docs) {
        final txSnap = await tx.get(doc.reference);
        if (txSnap.exists) {
          final parsed = TransactionModel.fromFirestore(txSnap);
          existingTxs.add(parsed);
          txRefsById[parsed.id] = doc.reference;
        }
      }

      final cardSnapshots = await _loadCardAndInvoiceSnapshots(
        tx: tx,
        userId: userId,
        occurrences: existingTxs.where((item) => !item.status.isSettled),
      );

      final plan = RecurringScheduleCalculator.planReconciliationForRuleUpdate(
        oldRule: oldRule,
        updatedRule: updated,
        existingOccurrences: existingTxs,
        paidInvoiceIds: cardSnapshots.paidInvoiceIds,
      );

      final deletedIds = plan.toDelete.map((item) => item.id).toSet();
      final invoiceDeltaById = <String, int>{};
      final cardDeltaById = <String, int>{};

      for (final item in plan.toDelete) {
        final sign = item.kind == TransactionKind.cardRefund ? 1 : -1;
        _accumulateCardImpact(
          item: item,
          signedDelta: sign * item.amountCents,
          invoiceDeltaById: invoiceDeltaById,
          cardDeltaById: cardDeltaById,
        );
      }
      for (final patch in plan.toUpdate) {
        final sign =
            patch.transaction.kind == TransactionKind.cardRefund ? -1 : 1;
        _accumulateCardImpact(
          item: patch.transaction,
          signedDelta: sign * patch.amountDeltaCents,
          invoiceDeltaById: invoiceDeltaById,
          cardDeltaById: cardDeltaById,
        );
      }

      // 2. ESCRITAS ATÔMICAS.
      tx.update(ruleRef, payload);

      for (final item in plan.toDelete) {
        final ref = txRefsById[item.id];
        if (ref != null) {
          tx.delete(ref);
        }
      }

      for (final patch in plan.toUpdate) {
        final ref = txRefsById[patch.transaction.id];
        if (ref != null) {
          tx.update(ref, <String, dynamic>{
            'description': patch.description,
            'amountCents': patch.amountCents,
            'categoryId': patch.categoryId,
            'notes': patch.notes,
            'updatedAt': FirestoreUtils.toMillisTimestamp(now),
          });
        }
      }

      _applyCardInvoiceAndLimitWrites(
        tx: tx,
        now: now,
        invoiceDeltaById: invoiceDeltaById,
        cardDeltaById: cardDeltaById,
        invoiceRefs: cardSnapshots.invoiceRefs,
        invoiceSnaps: cardSnapshots.invoiceSnaps,
        cardRefs: cardSnapshots.cardRefs,
        cardSnaps: cardSnapshots.cardSnaps,
        invoiceTxsMap: invoiceTxsMap,
        deletedIds: deletedIds,
      );
    });

    if (updated.status == RecurringStatus.active) {
      await _generateMissingOccurrencesForRule(
        userId: userId,
        rule: updated,
        referenceDate: now,
      );
    }
  }

  Future<void> setStatus({
    required String userId,
    required String ruleId,
    required RecurringStatus status,
  }) async {
    final now = DateTime.now();
    final docRef = _recurringCollection(userId).doc(ruleId);
    await docRef.update(<String, dynamic>{
      'status': status.storageValue,
      'updatedAt': FirestoreUtils.toMillisTimestamp(now),
    });

    if (status == RecurringStatus.active) {
      final snap = await docRef.get();
      if (snap.exists) {
        final rule = RecurringRuleModel.fromFirestore(snap);
        await _generateMissingOccurrencesForRule(
          userId: userId,
          rule: rule,
          referenceDate: now,
        );
      }
    }
  }

  Future<void> deleteRule({
    required String userId,
    required String ruleId,
  }) async {
    await _recurringCollection(userId).doc(ruleId).delete();
  }

  Future<int> syncOccurrences({
    required String userId,
    DateTime? referenceDate,
  }) async {
    final ref = referenceDate ?? DateTime.now();
    final activeRulesSnap = await _recurringCollection(userId)
        .where('status', isEqualTo: RecurringStatus.active.storageValue)
        .get();

    var createdTotal = 0;
    for (final doc in activeRulesSnap.docs) {
      final rule = RecurringRuleModel.fromFirestore(doc);
      createdTotal += await _generateMissingOccurrencesForRule(
        userId: userId,
        rule: rule,
        referenceDate: ref,
      );
    }
    return createdTotal;
  }

  Future<int> _generateMissingOccurrencesForRule({
    required String userId,
    required RecurringRuleEntity rule,
    required DateTime referenceDate,
  }) async {
    final specs = RecurringScheduleCalculator.computeOccurrencesInWindow(
      rule: rule,
      referenceDate: referenceDate,
    );
    if (specs.isEmpty) return 0;

    final ruleRef = _recurringCollection(userId).doc(rule.id);

    return _db.runTransaction<int>((tx) async {
      // 1. TODAS AS LEITURAS ANTES DE QUALQUER ESCRITA.
      final freshRuleSnap = await tx.get(ruleRef);
      if (!freshRuleSnap.exists) return 0;
      final freshRule = RecurringRuleModel.fromFirestore(freshRuleSnap);
      if (freshRule.status != RecurringStatus.active) return 0;

      final skipped = freshRule.skippedOccurrenceKeys.toSet();
      final missingSpecs = <RecurringOccurrenceSpec>[];
      for (final spec in specs) {
        if (skipped.contains(spec.occurrenceKey)) continue;
        final txRef = _transactionsCollection(userId).doc(spec.transactionDocId);
        final txSnap = await tx.get(txRef);
        if (!txSnap.exists) {
          missingSpecs.add(spec);
        }
      }
      if (missingSpecs.isEmpty) return 0;

      final now = DateTime.now();

      if (freshRule.isCardTarget) {
        final cardRef = _userDoc(userId)
            .collection(FirestoreCollections.creditCards)
            .doc(freshRule.cardId!);
        final cardSnap = await tx.get(cardRef);
        if (!cardSnap.exists) return 0;
        final card = CreditCardModel.fromFirestore(cardSnap);

        final specCycles = <String, InvoiceCycleTarget>{};
        final uniqueInvoiceIds = <String, InvoiceCycleTarget>{};
        for (final spec in missingSpecs) {
          final cycle = CreditCardCycleCalculator.resolveInvoiceForPurchase(
            cardId: card.id,
            purchaseDate: spec.scheduledDate,
            closingDay: card.closingDay,
            dueDay: card.dueDay,
          );
          specCycles[spec.transactionDocId] = cycle;
          uniqueInvoiceIds[cycle.invoiceId] = cycle;
        }

        final invoiceSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final invoiceRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        for (final invoiceId in uniqueInvoiceIds.keys) {
          final invRef = _userDoc(userId)
              .collection(FirestoreCollections.invoices)
              .doc(invoiceId);
          invoiceRefs[invoiceId] = invRef;
          invoiceSnaps[invoiceId] = await tx.get(invRef);
        }

        // 2. ESCRITAS ATÔMICAS PARA CARTÃO DE CRÉDITO.
        final specsToCreate = <RecurringOccurrenceSpec>[];
        final skippedPaidKeys = <String>[];
        for (final spec in missingSpecs) {
          final cycle = specCycles[spec.transactionDocId]!;
          final invSnap = invoiceSnaps[cycle.invoiceId];
          if (invSnap != null &&
              invSnap.exists &&
              InvoiceModel.fromFirestore(invSnap).status ==
                  InvoiceStatus.paid) {
            skippedPaidKeys.add(spec.occurrenceKey);
            continue;
          }
          specsToCreate.add(spec);
        }

        final addedByInvoice = <String, int>{};
        for (final spec in specsToCreate) {
          final cycle = specCycles[spec.transactionDocId]!;
          final txRef =
              _transactionsCollection(userId).doc(spec.transactionDocId);
          final txEntity = TransactionEntity(
            id: spec.transactionDocId,
            kind: TransactionKind.cardPurchase,
            description: freshRule.description,
            amountCents: freshRule.amountCents,
            categoryId: freshRule.categoryId,
            cardId: card.id,
            invoiceId: cycle.invoiceId,
            recurringId: freshRule.id,
            occurrenceKey: spec.occurrenceKey,
            competencyDate: spec.scheduledDate,
            dueDate: cycle.dueDate,
            status: TransactionStatus.pending,
            notes: freshRule.notes,
            createdAt: now,
            updatedAt: now,
          );
          tx.set(txRef, TransactionModel.toFirestore(txEntity));
          addedByInvoice[cycle.invoiceId] =
              (addedByInvoice[cycle.invoiceId] ?? 0) + freshRule.amountCents;
        }

        for (final entry in addedByInvoice.entries) {
          final invId = entry.key;
          final addedCents = entry.value;
          final invRef = invoiceRefs[invId]!;
          final invSnap = invoiceSnaps[invId]!;
          final cycle = uniqueInvoiceIds[invId]!;

          if (invSnap.exists) {
            final existingInv = InvoiceModel.fromFirestore(invSnap);
            tx.update(invRef, <String, dynamic>{
              'totalAmountCents': existingInv.totalAmountCents + addedCents,
              'updatedAt': FirestoreUtils.toMillisTimestamp(now),
            });
          } else {
            final newInv = InvoiceEntity(
              id: invId,
              cardId: card.id,
              referenceYear: cycle.referenceYear,
              referenceMonth: cycle.referenceMonth,
              closingDate: cycle.closingDate,
              dueDate: cycle.dueDate,
              totalAmountCents: addedCents,
              paidAmountCents: 0,
              status: InvoiceStatus.open,
              createdAt: now,
              updatedAt: now,
            );
            tx.set(invRef, InvoiceModel.toFirestore(newInv));
          }
        }

        if (specsToCreate.isNotEmpty) {
          tx.update(cardRef, <String, dynamic>{
            'usedLimitCents': card.usedLimitCents +
                (freshRule.amountCents * specsToCreate.length),
            'updatedAt': FirestoreUtils.toMillisTimestamp(now),
          });
        }

        if (skippedPaidKeys.isNotEmpty) {
          final mergedSkipped = <String>[
            ...freshRule.skippedOccurrenceKeys,
            for (final key in skippedPaidKeys)
              if (!freshRule.skippedOccurrenceKeys.contains(key)) key,
          ];
          final trimmedSkipped = mergedSkipped.length > 200
              ? mergedSkipped.sublist(mergedSkipped.length - 200)
              : mergedSkipped;
          tx.update(ruleRef, <String, dynamic>{
            if (specsToCreate.isNotEmpty)
              'lastGeneratedKey': specsToCreate.last.occurrenceKey,
            'skippedOccurrenceKeys': trimmedSkipped,
            'updatedAt': FirestoreUtils.toMillisTimestamp(now),
          });
          return specsToCreate.length;
        }
        if (specsToCreate.isEmpty) {
          return 0;
        }
      } else {
        if (freshRule.accountId == null || freshRule.accountId!.isEmpty) {
          return 0;
        }
        final accountRef = _userDoc(userId)
            .collection(FirestoreCollections.accounts)
            .doc(freshRule.accountId!);
        final accountSnap = await tx.get(accountRef);
        if (!accountSnap.exists) return 0;

        // 2. ESCRITAS ATÔMICAS PARA CONTA (RECEITA/DESPESA PREVISTA).
        final txKind = freshRule.kind == RecurringKind.income
            ? TransactionKind.income
            : TransactionKind.expense;

        for (final spec in missingSpecs) {
          final txRef =
              _transactionsCollection(userId).doc(spec.transactionDocId);
          final txEntity = TransactionEntity(
            id: spec.transactionDocId,
            kind: txKind,
            description: freshRule.description,
            amountCents: freshRule.amountCents,
            categoryId: freshRule.categoryId,
            accountId: freshRule.accountId,
            recurringId: freshRule.id,
            occurrenceKey: spec.occurrenceKey,
            competencyDate: spec.scheduledDate,
            dueDate: spec.scheduledDate,
            status: TransactionStatus.pending,
            notes: freshRule.notes,
            createdAt: now,
            updatedAt: now,
          );
          tx.set(txRef, TransactionModel.toFirestore(txEntity));
        }
      }

      tx.update(ruleRef, <String, dynamic>{
        'lastGeneratedKey': missingSpecs.last.occurrenceKey,
        'updatedAt': FirestoreUtils.toMillisTimestamp(now),
      });

      return missingSpecs.length;
    });
  }

  Future<void> updateSingleCardOccurrence({
    required String userId,
    required String transactionId,
    required String description,
    required int amountCents,
    String? notes,
  }) async {
    final txRef = _transactionsCollection(userId).doc(transactionId);
    final now = DateTime.now();

    await _db.runTransaction<void>((tx) async {
      final txSnap = await tx.get(txRef);
      if (!txSnap.exists) {
        throw const ValidationFailure('Ocorrência não encontrada.');
      }
      final existing = TransactionModel.fromFirestore(txSnap);
      if (existing.kind != TransactionKind.cardPurchase ||
          existing.status.isSettled) {
        throw const ValidationFailure(
          'Somente ocorrências em aberto no cartão podem ser ajustadas por aqui.',
        );
      }

      DocumentReference<Map<String, dynamic>>? cardRef;
      DocumentSnapshot<Map<String, dynamic>>? cardSnap;
      if (existing.cardId != null && existing.cardId!.isNotEmpty) {
        cardRef = _userDoc(userId)
            .collection(FirestoreCollections.creditCards)
            .doc(existing.cardId!);
        cardSnap = await tx.get(cardRef);
      }

      DocumentReference<Map<String, dynamic>>? invoiceRef;
      DocumentSnapshot<Map<String, dynamic>>? invoiceSnap;
      if (existing.invoiceId != null && existing.invoiceId!.isNotEmpty) {
        invoiceRef = _userDoc(userId)
            .collection(FirestoreCollections.invoices)
            .doc(existing.invoiceId!);
        invoiceSnap = await tx.get(invoiceRef);
      }

      if (invoiceSnap != null && invoiceSnap.exists) {
        final invoice = InvoiceModel.fromFirestore(invoiceSnap);
        if (invoice.status == InvoiceStatus.paid) {
          throw const ValidationFailure(
            'Não é possível editar ocorrência de uma fatura já paga.',
          );
        }
      }

      final delta = amountCents - existing.amountCents;
      tx.update(txRef, <String, dynamic>{
        'description': description.trim(),
        'amountCents': amountCents,
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'updatedAt': FirestoreUtils.toMillisTimestamp(now),
      });

      if (delta != 0 && invoiceRef != null && invoiceSnap != null && invoiceSnap.exists) {
        final invoice = InvoiceModel.fromFirestore(invoiceSnap);
        final nextTotal = invoice.totalAmountCents + delta;
        tx.update(invoiceRef, <String, dynamic>{
          'totalAmountCents': nextTotal < 0 ? 0 : nextTotal,
          'updatedAt': FirestoreUtils.toMillisTimestamp(now),
        });
      }

      if (delta != 0 && cardRef != null && cardSnap != null && cardSnap.exists) {
        final card = CreditCardModel.fromFirestore(cardSnap);
        final nextUsed = card.usedLimitCents + delta;
        tx.update(cardRef, <String, dynamic>{
          'usedLimitCents': nextUsed < 0 ? 0 : nextUsed,
          'updatedAt': FirestoreUtils.toMillisTimestamp(now),
        });
      }
    });
  }

  Future<void> deleteThisAndFollowingOccurrences({
    required String userId,
    required TransactionEntity anchorOccurrence,
  }) async {
    final recurringId = anchorOccurrence.recurringId;
    if (recurringId == null || recurringId.isEmpty) {
      throw const ValidationFailure(
        'Lançamento não está vinculado a uma regra recorrente.',
      );
    }

    final now = DateTime.now();
    final ruleRef = _recurringCollection(userId).doc(recurringId);
    final existingTxQuery = await _transactionsCollection(userId)
        .where('recurringId', isEqualTo: recurringId)
        .get();
    final invoiceTxsMap =
        await _fetchInvoiceTransactionIds(userId, existingTxQuery.docs);

    final attachmentsToDelete = <TransactionAttachment>[];

    await _db.runTransaction<void>((tx) async {
      // 1. TODAS AS LEITURAS ANTES DE QUALQUER ESCRITA.
      final freshRuleSnap = await tx.get(ruleRef);
      final freshRule = freshRuleSnap.exists
          ? RecurringRuleModel.fromFirestore(freshRuleSnap)
          : null;

      final existingTxs = <TransactionEntity>[];
      final txRefsById = <String, DocumentReference<Map<String, dynamic>>>{};
      for (final doc in existingTxQuery.docs) {
        final snap = await tx.get(doc.reference);
        if (snap.exists) {
          final parsed = TransactionModel.fromFirestore(snap);
          existingTxs.add(parsed);
          txRefsById[parsed.id] = doc.reference;
        }
      }

      final targetIdx =
          existingTxs.indexWhere((t) => t.id == anchorOccurrence.id);
      if (targetIdx == -1) return;
      final freshTarget = existingTxs[targetIdx];

      final cardSnapshots = await _loadCardAndInvoiceSnapshots(
        tx: tx,
        userId: userId,
        occurrences: existingTxs,
      );

      if ((freshTarget.kind == TransactionKind.cardPurchase ||
              freshTarget.kind == TransactionKind.cardRefund) &&
          (freshTarget.status.isSettled ||
              (freshTarget.invoiceId != null &&
                  cardSnapshots.paidInvoiceIds
                      .contains(freshTarget.invoiceId)))) {
        throw const ValidationFailure(
          'Não é possível excluir um lançamento de uma fatura já paga.',
        );
      }

      final plan = RecurringScheduleCalculator.planThisAndFollowingDeletion(
        rule: freshRule,
        targetOccurrence: freshTarget,
        allRuleOccurrences: existingTxs,
        paidInvoiceIds: cardSnapshots.paidInvoiceIds,
        referenceDate: now,
      );

      final accountRefs = <String, DocumentReference<Map<String, dynamic>>>{};
      final accountSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      final accountDeltaById = <String, int>{};

      for (final item in plan.toDelete) {
        attachmentsToDelete.addAll(item.attachments);
        final accId = item.accountId;
        if (accId != null && accId.isNotEmpty) {
          final delta = item.signedBalanceDeltaForAccount(accId);
          if (delta != 0) {
            accountDeltaById[accId] = (accountDeltaById[accId] ?? 0) - delta;
            if (!accountRefs.containsKey(accId)) {
              final accRef = _userDoc(userId)
                  .collection(FirestoreCollections.accounts)
                  .doc(accId);
              accountRefs[accId] = accRef;
              accountSnaps[accId] = await tx.get(accRef);
            }
          }
        }
      }

      final deletedIds = plan.toDelete.map((item) => item.id).toSet();
      final invoiceDeltaById = <String, int>{};
      final cardDeltaById = <String, int>{};
      for (final item in plan.toDelete) {
        final sign = item.kind == TransactionKind.cardRefund ? 1 : -1;
        _accumulateCardImpact(
          item: item,
          signedDelta: sign * item.amountCents,
          invoiceDeltaById: invoiceDeltaById,
          cardDeltaById: cardDeltaById,
        );
      }

      // 2. ESCRITAS ATÔMICAS.
      for (final item in plan.toDelete) {
        final ref = txRefsById[item.id];
        if (ref != null) {
          tx.delete(ref);
        }
      }

      _applyCardInvoiceAndLimitWrites(
        tx: tx,
        now: now,
        invoiceDeltaById: invoiceDeltaById,
        cardDeltaById: cardDeltaById,
        invoiceRefs: cardSnapshots.invoiceRefs,
        invoiceSnaps: cardSnapshots.invoiceSnaps,
        cardRefs: cardSnapshots.cardRefs,
        cardSnaps: cardSnapshots.cardSnaps,
        invoiceTxsMap: invoiceTxsMap,
        deletedIds: deletedIds,
      );

      for (final entry in accountDeltaById.entries) {
        final accRef = accountRefs[entry.key];
        final accSnap = accountSnaps[entry.key];
        if (accRef != null && accSnap != null && accSnap.exists) {
          final account = AccountModel.fromFirestore(accSnap);
          tx.update(accRef, <String, dynamic>{
            'currentBalanceCents': account.currentBalanceCents + entry.value,
            'updatedAt': FirestoreUtils.toMillisTimestamp(now),
          });
        }
      }

      if (plan.updatedRule != null && freshRuleSnap.exists) {
        final nextRule = plan.updatedRule!.copyWith(updatedAt: now);
        tx.update(
          ruleRef,
          FirestoreUtils.withoutCreatedAt(
            RecurringRuleModel.toFirestore(nextRule),
          ),
        );
      }
    });

    await _attachmentStorage.deleteAttachmentsBestEffort(attachmentsToDelete);
  }
}
