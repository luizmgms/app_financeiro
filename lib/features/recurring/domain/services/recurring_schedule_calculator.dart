import 'package:equatable/equatable.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../transactions/domain/entities/transaction_entity.dart';
import '../entities/recurring_rule_entity.dart';

/// Especificação determinística de uma ocorrência gerada por uma regra recorrente.
class RecurringOccurrenceSpec extends Equatable {
  const RecurringOccurrenceSpec({
    required this.recurringId,
    required this.occurrenceKey,
    required this.transactionDocId,
    required this.scheduledDate,
    required this.dateKey,
  });

  final String recurringId;
  final String occurrenceKey;
  final String transactionDocId;
  final DateTime scheduledDate;
  final String dateKey;

  @override
  List<Object?> get props => [
        recurringId,
        occurrenceKey,
        transactionDocId,
        scheduledDate,
        dateKey,
      ];
}

/// Serviço puro para cálculo de calendário, chaves idempotentes e janela futura
/// das regras de recorrência sem dependência de Firebase.
abstract final class RecurringScheduleCalculator {
  static String dateKeyFor(DateTime date) => DateFormatter.isoDateKey(date);

  static String occurrenceKeyFor(String recurringId, DateTime date) =>
      '${recurringId}_${dateKeyFor(date)}';

  /// ID determinístico no Firestore para garantir idempotência entre cliente e backend.
  static String transactionDocIdFor(String recurringId, DateTime date) =>
      'rec_${recurringId}_${dateKeyFor(date)}';

  /// Extrai a data programada a partir de uma [occurrenceKey] no formato `{ruleId}_{YYYY-MM-DD}`.
  static DateTime? parseDateKeyFromOccurrenceKey(
    String recurringId,
    String? occurrenceKey,
  ) {
    if (recurringId.isEmpty || occurrenceKey == null) return null;
    final prefix = '${recurringId}_';
    if (!occurrenceKey.startsWith(prefix)) return null;
    final raw = occurrenceKey.substring(prefix.length);
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  /// Verifica se [candidateDate] pertence exatamente ao calendário da [rule]
  /// (considerando `startDate`, `endDate`, frequência e `skippedOccurrenceKeys`).
  static bool isDateOnRuleSchedule(
    RecurringRuleEntity rule,
    DateTime candidateDate,
  ) {
    final anchor = DateFormatter.dateOnly(rule.startDate);
    final target = DateFormatter.dateOnly(candidateDate);
    if (target.isBefore(anchor)) return false;

    if (rule.endDate != null) {
      final endDay = DateFormatter.dateOnly(rule.endDate!);
      if (target.isAfter(endDay)) return false;
    }

    if (rule.id.isNotEmpty &&
        rule.skippedOccurrenceKeys.contains(occurrenceKeyFor(rule.id, target))) {
      return false;
    }

    final dayInterval = switch (rule.frequency) {
      RecurringFrequency.daily => 1,
      RecurringFrequency.weekly => 7,
      RecurringFrequency.biweekly => 14,
      RecurringFrequency.custom =>
        (rule.customIntervalDays != null && rule.customIntervalDays! > 0)
            ? rule.customIntervalDays!
            : 1,
      _ => null,
    };

    if (dayInterval != null) {
      final anchorUtc = DateTime.utc(anchor.year, anchor.month, anchor.day);
      final targetUtc = DateTime.utc(target.year, target.month, target.day);
      final diffDays = targetUtc.difference(anchorUtc).inDays;
      return diffDays >= 0 && diffDays % dayInterval == 0;
    }

    final stepMonths = switch (rule.frequency) {
      RecurringFrequency.monthly => 1,
      RecurringFrequency.bimonthly => 2,
      RecurringFrequency.quarterly => 3,
      RecurringFrequency.semiannual => 6,
      RecurringFrequency.annual => 12,
      _ => 1,
    };

    final monthDiff =
        (target.year - anchor.year) * 12 + (target.month - anchor.month);
    if (monthDiff < 0 || monthDiff % stepMonths != 0) return false;

    final expected = dateAtOccurrenceIndex(
      anchorStartDate: anchor,
      occurrenceIndex: monthDiff ~/ stepMonths,
      frequency: rule.frequency,
      customIntervalDays: rule.customIntervalDays,
    );
    return expected == target;
  }

  /// Data programada de uma ocorrência a partir de `occurrenceKey` ou `competencyDate`.
  static DateTime scheduledDateOfOccurrence(TransactionEntity tx) {
    final recurringId = tx.recurringId ?? '';
    return parseDateKeyFromOccurrenceKey(recurringId, tx.occurrenceKey) ??
        DateFormatter.dateOnly(tx.competencyDate);
  }

  /// Planeja a exclusão da ocorrência [targetOccurrence] e de todas as ocorrências
  /// subsequentes elegíveis (`>= data da ocorrência`), ajustando `endDate`/`status`
  /// da regra quando a exclusão pertence à série ativa sem afetar lançamentos
  /// liquidados ou faturas já pagas.
  static RecurringRuleDeletionPlan planThisAndFollowingDeletion({
    required RecurringRuleEntity? rule,
    required TransactionEntity targetOccurrence,
    required Iterable<TransactionEntity> allRuleOccurrences,
    Set<String> paidInvoiceIds = const <String>{},
    DateTime? referenceDate,
  }) {
    final cutoffDate = scheduledDateOfOccurrence(targetOccurrence);
    final refDay = DateFormatter.dateOnly(referenceDate ?? DateTime.now());

    bool isPaidCardTx(TransactionEntity tx) {
      return (tx.kind == TransactionKind.cardPurchase ||
              tx.kind == TransactionKind.cardRefund) &&
          tx.invoiceId != null &&
          paidInvoiceIds.contains(tx.invoiceId);
    }

    final isTargetOnCurrentSeries = rule != null &&
        matchesRuleTarget(rule, targetOccurrence) &&
        isDateOnRuleSchedule(rule, cutoffDate);

    final toDelete = <TransactionEntity>[];
    for (final tx in allRuleOccurrences) {
      if (tx.id != targetOccurrence.id && tx.status.isSettled) continue;
      if (isPaidCardTx(tx)) continue;

      final txDate = scheduledDateOfOccurrence(tx);
      if (txDate.isBefore(cutoffDate)) continue;

      if (isTargetOnCurrentSeries) {
        if (matchesRuleTarget(rule, tx)) {
          toDelete.add(tx);
        }
      } else {
        final isPartOfCurrentSeries = rule != null &&
            matchesRuleTarget(rule, tx) &&
            isDateOnRuleSchedule(rule, txDate);
        if (isPartOfCurrentSeries) continue;

        final sameTarget = tx.kind == targetOccurrence.kind &&
            tx.cardId == targetOccurrence.cardId &&
            tx.accountId == targetOccurrence.accountId;
        if (sameTarget) {
          toDelete.add(tx);
        }
      }
    }

    if (rule == null) {
      return RecurringRuleDeletionPlan(
        toDelete: toDelete,
        updatedRule: null,
      );
    }

    final mergedSkipped = <String>[
      ...rule.skippedOccurrenceKeys,
      for (final item in toDelete)
        if (item.occurrenceKey != null &&
            item.occurrenceKey!.isNotEmpty &&
            !rule.skippedOccurrenceKeys.contains(item.occurrenceKey))
          item.occurrenceKey!,
    ];
    final trimmedSkipped = mergedSkipped.length > 200
        ? mergedSkipped.sublist(mergedSkipped.length - 200)
        : mergedSkipped;

    if (!isTargetOnCurrentSeries) {
      final updatedRule =
          trimmedSkipped.length == rule.skippedOccurrenceKeys.length
              ? null
              : rule.copyWith(skippedOccurrenceKeys: trimmedSkipped);
      return RecurringRuleDeletionPlan(
        toDelete: toDelete,
        updatedRule: updatedRule,
      );
    }

    final anchor = DateFormatter.dateOnly(rule.startDate);
    final previousDay = cutoffDate.subtract(const Duration(days: 1));
    if (previousDay.isBefore(anchor)) {
      return RecurringRuleDeletionPlan(
        toDelete: toDelete,
        updatedRule: rule.copyWith(
          status: RecurringStatus.canceled,
          skippedOccurrenceKeys: trimmedSkipped,
        ),
      );
    }

    final existingEnd =
        rule.endDate != null ? DateFormatter.dateOnly(rule.endDate!) : null;
    final nextEnd = (existingEnd != null && existingEnd.isBefore(previousDay))
        ? existingEnd
        : previousDay;
    final candidate = rule.copyWith(
      endDate: nextEnd,
      skippedOccurrenceKeys: trimmedSkipped,
    );
    final hasFutureOccurrence =
        nextScheduledDateFrom(candidate, refDay) != null;

    return RecurringRuleDeletionPlan(
      toDelete: toDelete,
      updatedRule: candidate.copyWith(
        status: hasFutureOccurrence ? rule.status : RecurringStatus.canceled,
      ),
    );
  }

  /// Verifica se o lançamento [tx] aponta para o mesmo destino (cartão/conta e tipo) da [rule].
  static bool matchesRuleTarget(
    RecurringRuleEntity rule,
    TransactionEntity tx,
  ) {
    if (rule.isCardTarget) {
      return tx.kind == TransactionKind.cardPurchase &&
          tx.cardId == rule.cardId &&
          (tx.accountId == null || tx.accountId!.isEmpty);
    }
    final expectedKind = rule.kind == RecurringKind.income
        ? TransactionKind.income
        : TransactionKind.expense;
    return tx.kind == expectedKind &&
        tx.accountId == rule.accountId &&
        (tx.cardId == null || tx.cardId!.isEmpty);
  }

  /// Planeja remoções de ocorrências órfãs e atualizações de ocorrências pendentes
  /// válidas quando uma regra é editada, preservando sempre lançamentos liquidados
  /// e faturas já pagas.
  static RecurringRuleReconciliationPlan planReconciliationForRuleUpdate({
    required RecurringRuleEntity oldRule,
    required RecurringRuleEntity updatedRule,
    required Iterable<TransactionEntity> existingOccurrences,
    Set<String> paidInvoiceIds = const <String>{},
  }) {
    final toDelete = <TransactionEntity>[];
    final toUpdate = <RecurringOccurrencePatch>[];

    final oldDesc = oldRule.description.trim();
    final newDesc = updatedRule.description.trim();
    final oldNotes =
        oldRule.notes?.trim().isEmpty == true ? null : oldRule.notes?.trim();
    final newNotes = updatedRule.notes?.trim().isEmpty == true
        ? null
        : updatedRule.notes?.trim();

    for (final tx in existingOccurrences) {
      if (tx.status.isSettled) continue;
      if ((tx.kind == TransactionKind.cardPurchase ||
              tx.kind == TransactionKind.cardRefund) &&
          tx.invoiceId != null &&
          paidInvoiceIds.contains(tx.invoiceId)) {
        continue;
      }

      final scheduledDate = scheduledDateOfOccurrence(tx);

      final keep = matchesRuleTarget(updatedRule, tx) &&
          isDateOnRuleSchedule(updatedRule, scheduledDate);
      if (!keep) {
        toDelete.add(tx);
        continue;
      }

      final nextDesc =
          (oldDesc != newDesc && tx.description == oldDesc) ? newDesc : tx.description;
      final shouldUpdateAmount = oldRule.amountCents != updatedRule.amountCents &&
          (!updatedRule.isVariableAmount || tx.amountCents == oldRule.amountCents);
      final nextAmount =
          shouldUpdateAmount ? updatedRule.amountCents : tx.amountCents;
      final nextCategory =
          (oldRule.categoryId != updatedRule.categoryId &&
                  tx.categoryId == oldRule.categoryId)
              ? updatedRule.categoryId
              : tx.categoryId;
      final nextNotes =
          (oldNotes != newNotes && tx.notes == oldNotes) ? newNotes : tx.notes;

      if (nextDesc != tx.description ||
          nextAmount != tx.amountCents ||
          nextCategory != tx.categoryId ||
          nextNotes != tx.notes) {
        toUpdate.add(
          RecurringOccurrencePatch(
            transaction: tx,
            description: nextDesc,
            amountCents: nextAmount,
            categoryId: nextCategory,
            notes: nextNotes,
          ),
        );
      }
    }

    return RecurringRuleReconciliationPlan(
      toDelete: toDelete,
      toUpdate: toUpdate,
    );
  }

  /// Calcula a [occurrenceIndex]-ésima data da série a partir de [anchorStartDate],
  /// preservando sempre o dia âncora (ex.: 31/01 -> 28/02 -> 31/03).
  static DateTime dateAtOccurrenceIndex({
    required DateTime anchorStartDate,
    required int occurrenceIndex,
    required RecurringFrequency frequency,
    int? customIntervalDays,
  }) {
    final anchor = DateFormatter.dateOnly(anchorStartDate);
    if (occurrenceIndex <= 0) return anchor;

    return switch (frequency) {
      RecurringFrequency.daily => anchor.add(Duration(days: occurrenceIndex)),
      RecurringFrequency.weekly =>
        anchor.add(Duration(days: occurrenceIndex * 7)),
      RecurringFrequency.biweekly =>
        anchor.add(Duration(days: occurrenceIndex * 14)),
      RecurringFrequency.monthly =>
        DateFormatter.addMonthsClampingDay(anchor, occurrenceIndex),
      RecurringFrequency.bimonthly =>
        DateFormatter.addMonthsClampingDay(anchor, occurrenceIndex * 2),
      RecurringFrequency.quarterly =>
        DateFormatter.addMonthsClampingDay(anchor, occurrenceIndex * 3),
      RecurringFrequency.semiannual =>
        DateFormatter.addMonthsClampingDay(anchor, occurrenceIndex * 6),
      RecurringFrequency.annual =>
        DateFormatter.addMonthsClampingDay(anchor, occurrenceIndex * 12),
      RecurringFrequency.custom => anchor.add(
          Duration(
            days: occurrenceIndex *
                ((customIntervalDays != null && customIntervalDays > 0)
                    ? customIntervalDays
                    : 1),
          ),
        ),
    };
  }

  /// Define o horizonte padrão de pré-geração conforme a cadência da recorrência.
  static DateTime defaultHorizonEnd(
    DateTime referenceDate,
    RecurringFrequency frequency, {
    int? customIntervalDays,
  }) {
    final ref = DateFormatter.dateOnly(referenceDate);
    final daysAhead = switch (frequency) {
      RecurringFrequency.daily => 14,
      RecurringFrequency.weekly || RecurringFrequency.biweekly => 45,
      RecurringFrequency.custom
          when customIntervalDays != null && customIntervalDays < 7 =>
        21,
      _ => 90,
    };
    return ref.add(Duration(days: daysAhead));
  }

  /// Retorna a lista ordenada de ocorrências ativas elegíveis para existir até o horizonte,
  /// omitindo chaves em `rule.skippedOccurrenceKeys` e respeitando `rule.endDate`.
  static List<RecurringOccurrenceSpec> computeOccurrencesInWindow({
    required RecurringRuleEntity rule,
    required DateTime referenceDate,
    DateTime? windowStartOverride,
    DateTime? horizonEndOverride,
    int maxOccurrences = 30,
  }) {
    if (rule.status != RecurringStatus.active || rule.id.isEmpty) {
      return const <RecurringOccurrenceSpec>[];
    }

    final anchor = DateFormatter.dateOnly(rule.startDate);
    final refDay = DateFormatter.dateOnly(referenceDate);
    final defaultLookbackStart = refDay.subtract(const Duration(days: 60));
    final lowerBound = windowStartOverride != null
        ? DateFormatter.dateOnly(windowStartOverride)
        : (anchor.isAfter(defaultLookbackStart) ? anchor : defaultLookbackStart);

    var upperBound = horizonEndOverride != null
        ? DateFormatter.dateOnly(horizonEndOverride)
        : defaultHorizonEnd(
            refDay,
            rule.frequency,
            customIntervalDays: rule.customIntervalDays,
          );

    if (rule.endDate != null) {
      final endDay = DateFormatter.dateOnly(rule.endDate!);
      if (endDay.isBefore(anchor)) {
        return const <RecurringOccurrenceSpec>[];
      }
      if (endDay.isBefore(upperBound)) {
        upperBound = endDay;
      }
    }

    if (upperBound.isBefore(anchor)) {
      return const <RecurringOccurrenceSpec>[];
    }

    final skipped = rule.skippedOccurrenceKeys.toSet();
    final specs = <RecurringOccurrenceSpec>[];

    // Limite seguro de iterações mesmo para regras antigas diárias.
    const maxSteps = 5000;
    for (var idx = 0; idx < maxSteps; idx++) {
      final candidate = dateAtOccurrenceIndex(
        anchorStartDate: anchor,
        occurrenceIndex: idx,
        frequency: rule.frequency,
        customIntervalDays: rule.customIntervalDays,
      );

      if (candidate.isAfter(upperBound)) break;
      if (candidate.isBefore(lowerBound)) continue;

      final dKey = dateKeyFor(candidate);
      final occKey = '${rule.id}_$dKey';
      if (skipped.contains(occKey)) continue;

      specs.add(
        RecurringOccurrenceSpec(
          recurringId: rule.id,
          occurrenceKey: occKey,
          transactionDocId: 'rec_$occKey',
          scheduledDate: DateFormatter.preserveTime(candidate, rule.startDate),
          dateKey: dKey,
        ),
      );

      if (specs.length >= maxOccurrences) break;
    }

    return specs;
  }

  /// Calcula a próxima data programada em ou após [referenceDate], ou `null` se encerrada.
  static DateTime? nextScheduledDateFrom(
    RecurringRuleEntity rule,
    DateTime referenceDate,
  ) {
    if (rule.status != RecurringStatus.active) return null;
    final anchor = DateFormatter.dateOnly(rule.startDate);
    final refDay = DateFormatter.dateOnly(referenceDate);
    final endDay =
        rule.endDate != null ? DateFormatter.dateOnly(rule.endDate!) : null;
    final skipped = rule.skippedOccurrenceKeys.toSet();

    for (var idx = 0; idx < 2000; idx++) {
      final candidate = dateAtOccurrenceIndex(
        anchorStartDate: anchor,
        occurrenceIndex: idx,
        frequency: rule.frequency,
        customIntervalDays: rule.customIntervalDays,
      );
      if (endDay != null && candidate.isAfter(endDay)) return null;
      if (candidate.isBefore(refDay)) continue;
      if (skipped.contains(occurrenceKeyFor(rule.id, candidate))) continue;
      return candidate;
    }
    return null;
  }
}

/// Alteração planejada para uma ocorrência pendente que permanece válida após edição da regra.
class RecurringOccurrencePatch extends Equatable {
  const RecurringOccurrencePatch({
    required this.transaction,
    required this.description,
    required this.amountCents,
    required this.categoryId,
    required this.notes,
  });

  final TransactionEntity transaction;
  final String description;
  final int amountCents;
  final String? categoryId;
  final String? notes;

  int get amountDeltaCents => amountCents - transaction.amountCents;

  @override
  List<Object?> get props => [
        transaction,
        description,
        amountCents,
        categoryId,
        notes,
      ];
}

/// Resultado determinístico da exclusão "esta e as próximas" em uma regra recorrente.
class RecurringRuleDeletionPlan extends Equatable {
  const RecurringRuleDeletionPlan({
    required this.toDelete,
    required this.updatedRule,
  });

  final List<TransactionEntity> toDelete;
  final RecurringRuleEntity? updatedRule;

  @override
  List<Object?> get props => [toDelete, updatedRule];
}

/// Resultado determinístico da conciliação de ocorrências ao editar uma regra recorrente.
class RecurringRuleReconciliationPlan extends Equatable {
  const RecurringRuleReconciliationPlan({
    required this.toDelete,
    required this.toUpdate,
  });

  final List<TransactionEntity> toDelete;
  final List<RecurringOccurrencePatch> toUpdate;

  @override
  List<Object?> get props => [toDelete, toUpdate];
}
