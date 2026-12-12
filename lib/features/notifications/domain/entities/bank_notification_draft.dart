import 'package:equatable/equatable.dart';

enum BankDraftKind {
  cardPurchase('card_purchase', 'Compra no cartão'),
  expense('expense', 'Despesa / PIX enviado'),
  income('income', 'Receita / PIX recebido');

  const BankDraftKind(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static BankDraftKind fromStorage(String? raw) {
    for (final kind in values) {
      if (kind.storageValue == raw) return kind;
    }
    return BankDraftKind.expense;
  }
}

/// Rascunho local gerado a partir de notificação bancária do Android,
/// mantido somente no dispositivo até confirmação ou descarte em 1 toque.
class BankNotificationDraft extends Equatable {
  const BankNotificationDraft({
    required this.id,
    required this.fingerprint,
    required this.packageName,
    required this.bankName,
    required this.rawTitle,
    required this.rawBody,
    required this.postedAt,
    required this.kind,
    required this.description,
    required this.amountCents,
    this.installmentCount = 1,
    this.cardLastDigits,
    this.matchedAccountId,
    this.matchedCardId,
    this.matchedCategoryId,
  });

  factory BankNotificationDraft.fromJson(Map<String, dynamic> json) {
    return BankNotificationDraft(
      id: json['id']?.toString() ?? '',
      fingerprint: json['fingerprint']?.toString() ?? '',
      packageName: json['packageName']?.toString() ?? '',
      bankName: json['bankName']?.toString() ?? 'Banco',
      rawTitle: json['rawTitle']?.toString() ?? '',
      rawBody: json['rawBody']?.toString() ?? '',
      postedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['postedAtMillis'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      ),
      kind: BankDraftKind.fromStorage(json['kind']?.toString()),
      description: json['description']?.toString() ?? '',
      amountCents: (json['amountCents'] as num?)?.toInt() ?? 0,
      installmentCount:
          ((json['installmentCount'] as num?)?.toInt() ?? 1).clamp(1, 48),
      cardLastDigits: json['cardLastDigits']?.toString(),
      matchedAccountId: json['matchedAccountId']?.toString(),
      matchedCardId: json['matchedCardId']?.toString(),
      matchedCategoryId: json['matchedCategoryId']?.toString(),
    );
  }

  final String id;
  final String fingerprint;
  final String packageName;
  final String bankName;
  final String rawTitle;
  final String rawBody;
  final DateTime postedAt;
  final BankDraftKind kind;
  final String description;
  final int amountCents;
  final int installmentCount;
  final String? cardLastDigits;
  final String? matchedAccountId;
  final String? matchedCardId;
  final String? matchedCategoryId;

  bool get isReadyForOneTap {
    if (amountCents <= 0 || description.trim().isEmpty) return false;
    if (matchedCategoryId == null || matchedCategoryId!.isEmpty) return false;
    return switch (kind) {
      BankDraftKind.cardPurchase =>
        matchedCardId != null && matchedCardId!.isNotEmpty,
      BankDraftKind.expense ||
      BankDraftKind.income =>
        matchedAccountId != null && matchedAccountId!.isNotEmpty,
    };
  }

  BankNotificationDraft copyWith({
    String? description,
    BankDraftKind? kind,
    int? amountCents,
    int? installmentCount,
    String? matchedAccountId,
    bool clearMatchedAccountId = false,
    String? matchedCardId,
    bool clearMatchedCardId = false,
    String? matchedCategoryId,
    bool clearMatchedCategoryId = false,
  }) {
    return BankNotificationDraft(
      id: id,
      fingerprint: fingerprint,
      packageName: packageName,
      bankName: bankName,
      rawTitle: rawTitle,
      rawBody: rawBody,
      postedAt: postedAt,
      kind: kind ?? this.kind,
      description: description ?? this.description,
      amountCents: amountCents ?? this.amountCents,
      installmentCount: (installmentCount ?? this.installmentCount).clamp(1, 48),
      cardLastDigits: cardLastDigits,
      matchedAccountId: clearMatchedAccountId
          ? null
          : (matchedAccountId ?? this.matchedAccountId),
      matchedCardId:
          clearMatchedCardId ? null : (matchedCardId ?? this.matchedCardId),
      matchedCategoryId: clearMatchedCategoryId
          ? null
          : (matchedCategoryId ?? this.matchedCategoryId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fingerprint': fingerprint,
      'packageName': packageName,
      'bankName': bankName,
      'rawTitle': rawTitle,
      'rawBody': rawBody,
      'postedAtMillis': postedAt.millisecondsSinceEpoch,
      'kind': kind.storageValue,
      'description': description,
      'amountCents': amountCents,
      'installmentCount': installmentCount,
      if (cardLastDigits != null) 'cardLastDigits': cardLastDigits,
      if (matchedAccountId != null) 'matchedAccountId': matchedAccountId,
      if (matchedCardId != null) 'matchedCardId': matchedCardId,
      if (matchedCategoryId != null) 'matchedCategoryId': matchedCategoryId,
    };
  }

  @override
  List<Object?> get props => [
        id,
        fingerprint,
        packageName,
        bankName,
        rawTitle,
        rawBody,
        postedAt,
        kind,
        description,
        amountCents,
        installmentCount,
        cardLastDigits,
        matchedAccountId,
        matchedCardId,
        matchedCategoryId,
      ];
}
