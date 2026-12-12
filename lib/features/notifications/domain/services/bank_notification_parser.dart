import '../../../accounts/domain/entities/account_entity.dart';
import '../../../categories/domain/entities/category_entity.dart';
import '../../../credit_cards/domain/entities/credit_card_entity.dart';
import '../entities/bank_notification_draft.dart';

/// Evento bruto capturado localmente pelo `NotificationListenerService` do Android.
class RawCapturedNotification {
  const RawCapturedNotification({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.bigText,
    required this.subText,
    required this.postedAtMillis,
  });

  factory RawCapturedNotification.fromMap(Map<Object?, Object?> map) {
    return RawCapturedNotification(
      id: map['id']?.toString() ?? '',
      packageName: map['packageName']?.toString() ?? '',
      appName: map['appName']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
      bigText: map['bigText']?.toString() ?? '',
      subText: map['subText']?.toString() ?? '',
      postedAtMillis: (map['postedAtMillis'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  final String id;
  final String packageName;
  final String appName;
  final String title;
  final String text;
  final String bigText;
  final String subText;
  final int postedAtMillis;
}

/// Parser determinístico para notificações de bancos e carteiras brasileiras
/// (PIX enviado/recebido, compras no crédito/débito e pagamentos), com rejeição de ruído.
abstract final class BankNotificationParser {
  static final RegExp _brlCurrencyRegex = RegExp(
    r'r\$\s*(\d{1,3}(?:\.\d{3})*(?:,\d{2})?|\d+(?:,\d{2}|\.\d{2})?)',
    caseSensitive: false,
  );
  static final RegExp _plainDecimalRegex = RegExp(
    r'\b(\d{1,3}(?:\.\d{3})*,\d{2})\b',
  );
  static final RegExp _cardFinalDigitsRegex = RegExp(
    r'(?:final|cartao|cartão|[•*]{2,4})\s*(\d{4})\b',
    caseSensitive: false,
  );
  static final RegExp _installmentsRegex = RegExp(
    r'(?:\bem\s*)?(\d{1,2})\s*(?:x\b|parcelas?\b)',
    caseSensitive: false,
  );

  static const List<String> _rejectionKeywords = <String>[
    'compra negada',
    'compra recusada',
    'nao aprovada',
    'nao autorizada',
    'compra cancelada',
    'saldo insuficiente',
    'limite insuficiente',
    'cartao bloqueado',
    'tentativa de compra',
    'fatura fechada',
    'sua fatura',
    'fatura disponivel',
    'boleto disponivel',
    'vence hoje',
    'vence amanha',
    'lembrete de pagamento',
    'limite disponivel',
    'aumente seu limite',
    'aumento de limite',
    'pre-aprovad',
    'emprestimo disponivel',
    'codigo de verificacao',
    'codigo de seguranca',
    'seu codigo',
    'token de seguranca',
    'chave de seguranca',
    'pix agendado',
    'agendamento de pix',
    'agendamento realizado',
    'sera debitad',
    'convite',
    'parcelamento de fatura',
  ];

  static BankNotificationDraft? parseRaw(
    RawCapturedNotification raw, {
    List<AccountEntity> accounts = const [],
    List<CreditCardEntity> cards = const [],
    List<CategoryEntity> categories = const [],
  }) {
    final effectiveBody =
        raw.bigText.trim().length >= raw.text.trim().length &&
                raw.bigText.trim().isNotEmpty
            ? raw.bigText.trim()
            : raw.text.trim();
    final combinedOriginal = [
      raw.title.trim(),
      effectiveBody,
      raw.subText.trim(),
    ].where((part) => part.isNotEmpty).join(' • ');

    if (combinedOriginal.isEmpty) return null;

    final folded = foldAccents(combinedOriginal.toLowerCase());
    if (_rejectionKeywords.any(folded.contains)) {
      return null;
    }

    final amountCents = extractAmountCents(combinedOriginal);
    if (amountCents == null || amountCents <= 0) {
      return null;
    }

    final kind = _classifyKind(
      folded,
      hasActiveCards: cards.any((c) => c.isActive),
    );
    if (kind == null) return null;

    final bankName = resolveBankName(raw.packageName, raw.appName, raw.title);
    final digitsMatch = _cardFinalDigitsRegex.firstMatch(combinedOriginal);
    final cardLastDigits = digitsMatch?.group(1);

    final installmentCount = kind == BankDraftKind.cardPurchase
        ? _extractInstallmentCount(folded)
        : 1;

    final description = _extractDescription(
      title: raw.title.trim(),
      body: effectiveBody,
      kind: kind,
      bankName: bankName,
    );

    final postedAt = DateTime.fromMillisecondsSinceEpoch(
      raw.postedAtMillis > 0
          ? raw.postedAtMillis
          : DateTime.now().millisecondsSinceEpoch,
    );

    final fingerprint = buildFingerprint(
      packageName: raw.packageName,
      title: raw.title,
      body: effectiveBody,
      amountCents: amountCents,
    );

    final initialDraft = BankNotificationDraft(
      id: raw.id.trim().isEmpty
          ? 'draft_${postedAt.millisecondsSinceEpoch}_${fingerprint.hashCode}'
          : raw.id.trim(),
      fingerprint: fingerprint,
      packageName: raw.packageName,
      bankName: bankName,
      rawTitle: raw.title.trim(),
      rawBody: effectiveBody,
      postedAt: postedAt,
      kind: kind,
      description: description,
      amountCents: amountCents,
      installmentCount: installmentCount,
      cardLastDigits: cardLastDigits,
    );

    return matchEntities(
      initialDraft,
      accounts: accounts,
      cards: cards,
      categories: categories,
    );
  }

  /// Tenta pré-selecionar conta, cartão e categoria reais do usuário para
  /// permitir confirmação com 1 toque.
  static BankNotificationDraft matchEntities(
    BankNotificationDraft draft, {
    required List<AccountEntity> accounts,
    required List<CreditCardEntity> cards,
    required List<CategoryEntity> categories,
  }) {
    final activeAccounts =
        accounts.where((a) => a.isActive).toList(growable: false);
    final activeCards = cards.where((c) => c.isActive).toList(growable: false);
    final bankKey = foldAccents(draft.bankName.toLowerCase());

    String? matchedAccountId = draft.matchedAccountId;
    if (matchedAccountId == null ||
        !activeAccounts.any((a) => a.id == matchedAccountId)) {
      matchedAccountId = _matchAccount(activeAccounts, bankKey);
    }

    String? matchedCardId = draft.matchedCardId;
    if (matchedCardId == null ||
        !activeCards.any((c) => c.id == matchedCardId)) {
      matchedCardId = _matchCard(
        activeCards,
        bankKey: bankKey,
        lastDigits: draft.cardLastDigits,
      );
    }

    final targetCategoryType = draft.kind == BankDraftKind.income
        ? CategoryType.income
        : CategoryType.expense;
    String? matchedCategoryId = draft.matchedCategoryId;
    final hasValidCat = matchedCategoryId != null &&
        categories.any(
          (c) =>
              c.id == matchedCategoryId &&
              c.isActive &&
              c.type == targetCategoryType,
        );
    if (!hasValidCat) {
      matchedCategoryId = _matchCategory(
        categories,
        description: draft.description,
        rawText: '${draft.rawTitle} ${draft.rawBody}',
        type: targetCategoryType,
      );
    }

    return draft.copyWith(
      matchedAccountId: matchedAccountId,
      clearMatchedAccountId: matchedAccountId == null,
      matchedCardId: matchedCardId,
      clearMatchedCardId: matchedCardId == null,
      matchedCategoryId: matchedCategoryId,
      clearMatchedCategoryId: matchedCategoryId == null,
    );
  }

  static String? _matchAccount(
    List<AccountEntity> activeAccounts,
    String bankKey,
  ) {
    if (activeAccounts.isEmpty) return null;
    if (bankKey.isNotEmpty) {
      final matches = activeAccounts.where((acc) {
        final name = foldAccents(acc.name.toLowerCase());
        final inst = foldAccents(acc.institution.toLowerCase());
        return _bankMatches(name, bankKey) || _bankMatches(inst, bankKey);
      }).toList(growable: false);
      if (matches.length == 1) return matches.first.id;
      if (matches.length > 1) {
        final checking = matches
            .where((a) => a.type == AccountType.checking)
            .toList(growable: false);
        if (checking.length == 1) return checking.first.id;
        return matches.first.id;
      }
    }
    if (activeAccounts.length == 1) {
      return activeAccounts.first.id;
    }
    return null;
  }

  static String? _matchCard(
    List<CreditCardEntity> activeCards, {
    required String bankKey,
    String? lastDigits,
  }) {
    if (activeCards.isEmpty) return null;
    if (lastDigits != null && lastDigits.isNotEmpty) {
      for (final card in activeCards) {
        final name = foldAccents(card.name.toLowerCase());
        if (name.contains(lastDigits)) return card.id;
      }
    }
    if (bankKey.isNotEmpty) {
      final matches = activeCards.where((card) {
        final name = foldAccents(card.name.toLowerCase());
        final inst = foldAccents(card.institution.toLowerCase());
        return _bankMatches(name, bankKey) || _bankMatches(inst, bankKey);
      }).toList(growable: false);
      if (matches.isNotEmpty) return matches.first.id;
    }
    if (activeCards.length == 1) {
      return activeCards.first.id;
    }
    return null;
  }

  static bool _bankMatches(String entityText, String bankKey) {
    if (entityText.isEmpty || bankKey.isEmpty) return false;
    if (entityText.contains(bankKey)) return true;
    if (bankKey == 'banco do brasil' &&
        (entityText.contains('bb') || entityText.contains('ourocard'))) {
      return true;
    }
    if (bankKey == 'c6 bank' && entityText.contains('c6')) return true;
    if (bankKey == 'mercado pago' && entityText.contains('mercadopago')) {
      return true;
    }
    return false;
  }

  static String? _matchCategory(
    List<CategoryEntity> categories, {
    required String description,
    required String rawText,
    required CategoryType type,
  }) {
    final matchingType = categories
        .where((c) => c.isActive && c.type == type)
        .toList(growable: false);
    if (matchingType.isEmpty) return null;

    final corpus = foldAccents('$description $rawText'.toLowerCase());

    final keywordGroups = type == CategoryType.income
        ? const <String, List<String>>{
            'salario': ['salario', 'folha', 'pagamento mensal', 'proventos'],
            'freelance': ['freela', 'freelance', 'servico', 'consultoria'],
            'rendimento': ['rendimento', 'dividendo', 'juros', 'resgate'],
            'pix': ['pix', 'transferencia recebida', 'reembolso'],
          }
        : const <String, List<String>>{
            'alimenta': [
              'ifood',
              'rappi',
              'restaurante',
              'padaria',
              'lanchonete',
              'pizzaria',
              'hamburgu',
              'cafeteria',
              'bar ',
              'acai',
              'mc ',
              'mcdonalds',
              'burger king',
            ],
            'mercado': [
              'supermercado',
              'mercado',
              'atacadao',
              'carrefour',
              'assai',
              'extra',
              'hortifruti',
            ],
            'transport': [
              'uber',
              '99app',
              '99 ',
              'posto',
              'shell',
              'ipiranga',
              'petrobras',
              'combustivel',
              'estacionamento',
              'pedagio',
            ],
            'saude': [
              'farmacia',
              'drogaria',
              'droga',
              'hospital',
              'clinica',
              'laboratorio',
              'medico',
              'odonto',
            ],
            'moradia': [
              'enel',
              'cemig',
              'copel',
              'equatorial',
              'sabesp',
              'energia',
              'agua',
              'aluguel',
              'condominio',
              'internet',
              'vivo',
              'claro',
              'tim ',
            ],
            'compra': [
              'amazon',
              'mercado livre',
              'mercadolivre',
              'shopee',
              'magalu',
              'shein',
              'aliexpress',
            ],
            'lazer': [
              'netflix',
              'spotify',
              'cinema',
              'ingresso',
              'steam',
              'playstation',
              'xbox',
            ],
          };

    for (final entry in keywordGroups.entries) {
      if (entry.value.any(corpus.contains)) {
        for (final category in matchingType) {
          final catName = foldAccents(category.name.toLowerCase());
          if (catName.contains(entry.key) ||
              (entry.key == 'mercado' && catName.contains('alimenta'))) {
            return category.id;
          }
        }
      }
    }

    // Fallback seguro: seleciona "Outros" se existir ou a primeira categoria ativa do tipo.
    for (final category in matchingType) {
      if (foldAccents(category.name.toLowerCase()).contains('outro')) {
        return category.id;
      }
    }
    return matchingType.first.id;
  }

  static BankDraftKind? _classifyKind(
    String folded, {
    required bool hasActiveCards,
  }) {
    const incomeCues = <String>[
      'pix recebido',
      'recebeu um pix',
      'voce recebeu',
      'transferencia recebida',
      'deposito recebido',
      'ted recebida',
      'doc recebido',
      'pagamento recebido',
      'pix de devolucao',
    ];
    if (incomeCues.any(folded.contains)) {
      return BankDraftKind.income;
    }

    const debitOrPixSentCues = <String>[
      'no debito',
      'na funcao debito',
      'cartao de debito',
      'debito em conta',
      'debito aprovado',
      'pix enviado',
      'enviou um pix',
      'voce enviou',
      'transferencia enviada',
      'pix realizado',
      'pagamento via pix',
      'pagamento efetuado',
      'pagamento realizado',
      'boleto pago',
      'conta paga',
    ];
    if (debitOrPixSentCues.any(folded.contains)) {
      return BankDraftKind.expense;
    }

    const cardCues = <String>[
      'cartao de credito',
      'no credito',
      'compra no credito',
      'compra aprovada',
      'cartao final',
      'ourocard',
      'itaucard',
      'mastercard',
      'visa ',
      'elo ',
      'amex',
      'passou no cartao',
      'aproximacao',
    ];
    if (cardCues.any(folded.contains)) {
      if (folded.contains('compra aprovada') &&
          !hasActiveCards &&
          !folded.contains('credito') &&
          !folded.contains('cartao')) {
        return BankDraftKind.expense;
      }
      return BankDraftKind.cardPurchase;
    }

    if (folded.contains('pagamento aprovado') ||
        folded.contains('voce comprou')) {
      return hasActiveCards ? BankDraftKind.cardPurchase : BankDraftKind.expense;
    }

    return null;
  }

  static int? extractAmountCents(String rawText) {
    final brlMatch = _brlCurrencyRegex.firstMatch(rawText);
    if (brlMatch != null) {
      final parsed = _parseDecimalStringToCents(brlMatch.group(1) ?? '');
      if (parsed != null && parsed > 0) return parsed;
    }

    final plainMatch = _plainDecimalRegex.firstMatch(rawText);
    if (plainMatch != null) {
      final parsed = _parseDecimalStringToCents(plainMatch.group(1) ?? '');
      if (parsed != null && parsed > 0) return parsed;
    }
    return null;
  }

  static int? _parseDecimalStringToCents(String rawNumber) {
    final clean = rawNumber.trim();
    if (clean.isEmpty) return null;

    if (clean.contains(',')) {
      final parts = clean.split(',');
      if (parts.length != 2) return null;
      final integerPart = parts[0].replaceAll('.', '').replaceAll(RegExp(r'\D'), '');
      final decimalPart = parts[1].replaceAll(RegExp(r'\D'), '').padRight(2, '0');
      if (integerPart.isEmpty) return null;
      final reais = int.tryParse(integerPart);
      final cents = int.tryParse(decimalPart.substring(0, 2));
      if (reais == null || cents == null) return null;
      return reais * 100 + cents;
    }

    if (clean.contains('.')) {
      final parts = clean.split('.');
      if (parts.length == 2 && parts[1].length == 2) {
        final reais = int.tryParse(parts[0].replaceAll(RegExp(r'\D'), ''));
        final cents = int.tryParse(parts[1].replaceAll(RegExp(r'\D'), ''));
        if (reais != null && cents != null) {
          return reais * 100 + cents;
        }
      }
      final whole = int.tryParse(clean.replaceAll(RegExp(r'\D'), ''));
      return whole != null ? whole * 100 : null;
    }

    final wholeOnly = int.tryParse(clean.replaceAll(RegExp(r'\D'), ''));
    return wholeOnly != null ? wholeOnly * 100 : null;
  }

  static int _extractInstallmentCount(String folded) {
    final match = _installmentsRegex.firstMatch(folded);
    if (match == null) return 1;
    final parsed = int.tryParse(match.group(1) ?? '');
    if (parsed == null || parsed < 2 || parsed > 48) return 1;
    return parsed;
  }

  static String _extractDescription({
    required String title,
    required String body,
    required BankDraftKind kind,
    required String bankName,
  }) {
    final combined = body.isNotEmpty ? body : title;

    if (kind == BankDraftKind.income) {
      // Ex: "Você recebeu um Pix de R$ 250,00 de Maria Oliveira."
      final senderMatch = RegExp(
        r'(?:pix|transfer[eê]ncia|valor|r\$\s*[\d.,]+)\s+(?:recebid[ao]\s+)?de\s+([A-Za-zÀ-ÿ0-9*._\- ]{2,45}?)(?=\s+(?:no\s+dia|em\s+\d|às\s+\d|pel[ao]|na\s+sua|com\s+)|[.,!]|$)',
        caseSensitive: false,
      ).firstMatch(combined);
      final candidate = _cleanEntityName(senderMatch?.group(1));
      if (candidate != null && !_looksLikeCurrencyOrNoise(candidate)) {
        return 'Pix de $candidate';
      }
      return 'Pix recebido — $bankName';
    }

    if (kind == BankDraftKind.expense) {
      final recipientMatch = RegExp(
        r'(?:para|destinad[ao]\s+a|a\s+favor\s+de)\s+([A-Za-zÀ-ÿ0-9*._\- ]{2,45}?)(?=\s+(?:no\s+dia|no\s+valor|em\s+\d|via\s+|pel[ao]|com\s+)|[.,!]|$)',
        caseSensitive: false,
      ).firstMatch(combined);
      final recipient = _cleanEntityName(recipientMatch?.group(1));
      if (recipient != null && !_looksLikeCurrencyOrNoise(recipient)) {
        return 'Pix para $recipient';
      }
    }

    // Padrão Google Wallet: título = estabelecimento, corpo = "R$ 28,50 • Mastercard •••• 1234"
    if (title.isNotEmpty &&
        !foldAccents(title.toLowerCase()).contains('compra') &&
        !foldAccents(title.toLowerCase()).contains('pix') &&
        !foldAccents(title.toLowerCase()).contains('aprovada') &&
        body.contains('•')) {
      final cleanedTitle = _cleanEntityName(title);
      if (cleanedTitle != null && !_looksLikeCurrencyOrNoise(cleanedTitle)) {
        return cleanedTitle;
      }
    }

    // Padrão comum: "Compra ... em <Estabelecimento> no valor / com seu cartão"
    final merchantAfterEm = RegExp(
      r'\bem\s+([A-Za-zÀ-ÿ0-9*&._\-/ ]{2,48}?)(?=\s+(?:no\s+valor|no\s+cart[aã]o|com\s+(?:seu|o|a|cart[aã]o)|cart[aã]o|na\s+data|dia\s+\d|em\s+\d{1,2}x|em\s+\d{2}/\d{2}|às\s+\d|pelo\s+)|[.,!]|$)',
      caseSensitive: false,
    ).firstMatch(combined);
    final candidateEm = _cleanEntityName(merchantAfterEm?.group(1));
    if (candidateEm != null &&
        !_looksLikeCurrencyOrNoise(candidateEm) &&
        !RegExp(r'^\d{1,2}[/\-]\d{1,2}').hasMatch(candidateEm) &&
        !RegExp(r'^\d{1,2}x$', caseSensitive: false).hasMatch(candidateEm)) {
      return candidateEm;
    }

    // Padrão Itaú/BB separado por vírgula: "CARTAO FINAL 1234, IFOOD *IFOOD, R$ 35,90"
    final parts = combined.split(',');
    if (parts.length >= 3) {
      for (final part in parts) {
        final trimmed = part.trim();
        final foldedPart = foldAccents(trimmed.toLowerCase());
        if (trimmed.length < 3 ||
            foldedPart.contains('compra') ||
            foldedPart.contains('cartao') ||
            foldedPart.contains('final') ||
            _brlCurrencyRegex.hasMatch(trimmed) ||
            RegExp(r'^(em\s+)?\d{2}/\d{2}').hasMatch(foldedPart)) {
          continue;
        }
        return _cleanEntityName(trimmed) ?? trimmed;
      }
    }

    return switch (kind) {
      BankDraftKind.cardPurchase => 'Compra no cartão — $bankName',
      BankDraftKind.expense => 'Pagamento / Pix — $bankName',
      BankDraftKind.income => 'Pix recebido — $bankName',
    };
  }

  static String? _cleanEntityName(String? raw) {
    if (raw == null) return null;
    final collapsed = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s\-:•]+|[\s\-:•.,;!]+$'), '')
        .trim();
    if (collapsed.length < 2) return null;
    return collapsed;
  }

  static bool _looksLikeCurrencyOrNoise(String text) {
    final lower = foldAccents(text.toLowerCase());
    return lower.startsWith('r\$') ||
        lower == 'valor' ||
        lower == 'credito' ||
        lower == 'debito' ||
        lower == 'sua conta' ||
        lower == 'seu cartao';
  }

  static String resolveBankName(
    String packageName,
    String appName,
    String title,
  ) {
    final pkg = packageName.toLowerCase();
    final combined = '$pkg ${foldAccents(appName.toLowerCase())} ${foldAccents(title.toLowerCase())}';

    const known = <String, String>{
      'com.nu.': 'Nubank',
      'nubank': 'Nubank',
      'itau': 'Itaú',
      'intermedium': 'Inter',
      'banco inter': 'Inter',
      'bradesco': 'Bradesco',
      'santander': 'Santander',
      'br.com.bb': 'Banco do Brasil',
      'banco do brasil': 'Banco do Brasil',
      'ourocard': 'Banco do Brasil',
      'caixa': 'Caixa',
      'c6bank': 'C6 Bank',
      'c6 bank': 'C6 Bank',
      'btg': 'BTG Pactual',
      'picpay': 'PicPay',
      'mercadopago': 'Mercado Pago',
      'mercado pago': 'Mercado Pago',
      'uol.ps': 'PagBank',
      'pagbank': 'PagBank',
      'pagseguro': 'PagBank',
      'neon': 'Neon',
      'xp.': 'XP',
      'sicredi': 'Sicredi',
      'sicoob': 'Sicoob',
      'banrisul': 'Banrisul',
      'safra': 'Safra',
      'willbank': 'Will Bank',
      'digio': 'Digio',
      'walletnfcrel': 'Google Wallet',
      'samsungpay': 'Samsung Wallet',
      'spay': 'Samsung Wallet',
    };

    for (final entry in known.entries) {
      if (combined.contains(entry.key)) {
        return entry.value;
      }
    }

    if (appName.trim().isNotEmpty && appName.trim() != packageName.trim()) {
      return appName.trim();
    }
    return 'Banco';
  }

  static String buildFingerprint({
    required String packageName,
    required String title,
    required String body,
    required int amountCents,
  }) {
    final normalizedTitle = title.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalizedBody = body.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '${packageName.trim().toLowerCase()}|$amountCents|$normalizedTitle|$normalizedBody';
  }

  static String foldAccents(String input) {
    return input
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c');
  }
}
