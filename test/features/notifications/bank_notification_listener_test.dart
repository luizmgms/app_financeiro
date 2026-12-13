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
import 'package:finance_control/features/notifications/application/providers/notification_providers.dart';
import 'package:finance_control/features/notifications/data/datasources/bank_notification_listener_service.dart';
import 'package:finance_control/features/notifications/domain/entities/app_notification_entity.dart';
import 'package:finance_control/features/notifications/domain/entities/bank_notification_draft.dart';
import 'package:finance_control/features/notifications/domain/repositories/notification_repository.dart';
import 'package:finance_control/features/notifications/domain/services/bank_notification_parser.dart';
import 'package:finance_control/features/notifications/presentation/pages/notifications_page.dart';
import 'package:finance_control/features/profile/application/providers/profile_providers.dart';
import 'package:finance_control/features/profile/domain/entities/user_profile.dart';
import 'package:finance_control/features/profile/domain/repositories/profile_repository.dart';
import 'package:finance_control/features/transactions/application/providers/transaction_providers.dart';
import 'package:finance_control/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finance_control/features/transactions/domain/repositories/transaction_repository.dart';
import 'package:finance_control/shared/providers/app_bootstrap_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _BankTestStore {
  final List<AccountEntity> accounts = [];
  final List<CreditCardEntity> cards = [];
  final List<CategoryEntity> categories = [];
  final List<TransactionEntity> createdTransactions = [];
  final List<Map<String, dynamic>> createdCardPurchases = [];
  final List<AppNotificationEntity> notifications = [];
  UserProfile? profile;

  final _accountsCtrl = StreamController<List<AccountEntity>>.broadcast();
  final _cardsCtrl = StreamController<List<CreditCardEntity>>.broadcast();
  final _catsCtrl = StreamController<List<CategoryEntity>>.broadcast();
  final _txCtrl = StreamController<List<TransactionEntity>>.broadcast();
  final _notifsCtrl = StreamController<List<AppNotificationEntity>>.broadcast();

  void dispose() {
    _accountsCtrl.close();
    _cardsCtrl.close();
    _catsCtrl.close();
    _txCtrl.close();
    _notifsCtrl.close();
  }
}

class _FakeBankAuthRepo implements AuthRepository {
  static const user = AuthUser(
    uid: 'u_bank',
    email: 'luiz@financecontrol.app',
    displayName: 'Luiz',
    emailVerified: true,
    isApproved: true,
    providerIds: ['password'],
  );

  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(user);

  @override
  AuthUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankAccountRepo implements AccountRepository {
  _FakeBankAccountRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<List<AccountEntity>> watchAccounts(String userId) async* {
    yield List.unmodifiable(store.accounts);
    yield* store._accountsCtrl.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankCardRepo implements CreditCardRepository {
  _FakeBankCardRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<List<CreditCardEntity>> watchCards(String userId) async* {
    yield List.unmodifiable(store.cards);
    yield* store._cardsCtrl.stream;
  }

  @override
  Stream<List<InvoiceEntity>> watchInvoices(String userId) =>
      Stream.value(const <InvoiceEntity>[]);

  @override
  Future<TransactionEntity> recordCardPurchase({
    required String userId,
    required String cardId,
    required String categoryId,
    required String description,
    required int totalAmountCents,
    required DateTime purchaseDate,
    int installmentCount = 1,
    String? notes,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {
    store.createdCardPurchases.add({
      'cardId': cardId,
      'categoryId': categoryId,
      'description': description,
      'totalAmountCents': totalAmountCents,
      'installmentCount': installmentCount,
      'notes': notes,
    });
    return TransactionEntity(
      id: 'card_tx_${store.createdCardPurchases.length}',
      kind: TransactionKind.cardPurchase,
      description: description,
      amountCents: totalAmountCents,
      categoryId: categoryId,
      cardId: cardId,
      competencyDate: purchaseDate,
      status: TransactionStatus.paid,
      totalInstallments: installmentCount,
      createdAt: purchaseDate,
      updatedAt: purchaseDate,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankCategoryRepo implements CategoryRepository {
  _FakeBankCategoryRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<List<CategoryEntity>> watchCategories(String userId) async* {
    yield List.unmodifiable(store.categories);
    yield* store._catsCtrl.stream;
  }

  @override
  Future<void> seedDefaultCategoriesIfNeeded(String userId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankTransactionRepo implements TransactionRepository {
  _FakeBankTransactionRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<List<TransactionEntity>> watchTransactions(String userId) async* {
    yield List.unmodifiable(store.createdTransactions);
    yield* store._txCtrl.stream;
  }

  @override
  Future<TransactionEntity> createTransaction({
    required String userId,
    required TransactionEntity transaction,
    List<PickedAttachment> newAttachments = const <PickedAttachment>[],
  }) async {
    final saved = transaction.copyWith(
      id: 'tx_${store.createdTransactions.length + 1}',
    );
    store.createdTransactions.add(saved);
    store._txCtrl.add(List.unmodifiable(store.createdTransactions));
    return saved;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankProfileRepo implements ProfileRepository {
  _FakeBankProfileRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(store.profile);

  @override
  Future<UserProfile> ensureProfile({required AuthUser user}) async =>
      store.profile ??
      UserProfile(
        uid: user.uid,
        displayName: user.displayName,
        email: user.email,
        createdAt: DateTime(2026, 12, 11),
        updatedAt: DateTime(2026, 12, 11),
      );

  @override
  Future<void> updateProfile(UserProfile profile) async {
    store.profile = profile;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBankNotificationRepo implements NotificationRepository {
  _FakeBankNotificationRepo(this.store);
  final _BankTestStore store;

  @override
  Stream<List<AppNotificationEntity>> watchNotifications(String userId) async* {
    yield List.unmodifiable(store.notifications);
    yield* store._notifsCtrl.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

_BankTestStore _seedBankStore() {
  final now = DateTime(2026, 12, 11, 20, 0);
  final store = _BankTestStore();
  store.categories.addAll(DefaultCategories.build(now));
  store.accounts.addAll([
    AccountEntity(
      id: 'acc_nu',
      name: 'NuConta Principal',
      institution: 'Nubank',
      type: AccountType.checking,
      initialBalanceCents: 100000,
      currentBalanceCents: 100000,
      colorHex: '#8B5CF6',
      iconName: 'account_balance',
      openedAt: now,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ),
    AccountEntity(
      id: 'acc_inter',
      name: 'Conta Inter',
      institution: 'Inter',
      type: AccountType.checking,
      initialBalanceCents: 50000,
      currentBalanceCents: 50000,
      colorHex: '#F59E0B',
      iconName: 'account_balance',
      openedAt: now,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ),
  ]);
  store.cards.addAll([
    CreditCardEntity(
      id: 'card_nu',
      name: 'Nubank Ultravioleta 1234',
      institution: 'Nubank',
      brand: CardBrand.mastercard,
      totalLimitCents: 800000,
      usedLimitCents: 0,
      closingDay: 5,
      dueDay: 12,
      paymentAccountId: 'acc_nu',
      colorHex: '#8B5CF6',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ),
    CreditCardEntity(
      id: 'card_itau',
      name: 'Itaucard 5678',
      institution: 'Itaú',
      brand: CardBrand.visa,
      totalLimitCents: 500000,
      usedLimitCents: 0,
      closingDay: 10,
      dueDay: 17,
      colorHex: '#EF4444',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ),
  ]);
  return store;
}

ProviderContainer _createBankContainer({
  required _BankTestStore store,
  required BankNotificationListenerService listenerService,
  LocalStorageService? storage,
}) {
  return ProviderContainer(
    overrides: [
      localStorageServiceProvider.overrideWithValue(
        storage ?? LocalStorageService(),
      ),
      appBootstrapStateProvider.overrideWithValue(
        const AppBootstrapState(
          firebase: FirebaseBootstrapState(
            status: FirebaseConnectionStatus.connected,
            message: 'Conectado',
            projectId: 'finance-test',
          ),
          localStorageInitialized: false,
        ),
      ),
      authRepositoryProvider.overrideWithValue(_FakeBankAuthRepo()),
      currentAuthUserProvider.overrideWithValue(_FakeBankAuthRepo.user),
      accountRepositoryProvider.overrideWithValue(_FakeBankAccountRepo(store)),
      creditCardRepositoryProvider.overrideWithValue(_FakeBankCardRepo(store)),
      categoryRepositoryProvider.overrideWithValue(_FakeBankCategoryRepo(store)),
      transactionRepositoryProvider
          .overrideWithValue(_FakeBankTransactionRepo(store)),
      profileRepositoryProvider.overrideWithValue(_FakeBankProfileRepo(store)),
      notificationRepositoryProvider
          .overrideWithValue(_FakeBankNotificationRepo(store)),
      notificationServiceProvider.overrideWithValue(
        NotificationService(const FirebaseBootstrapState.awaitingConfiguration()),
      ),
      bankNotificationListenerServiceProvider
          .overrideWithValue(listenerService),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await initializeDateFormatting('en_US');
  });

  group('BankNotificationParser unit tests', () {
    test(
        'parses Nubank card purchase, Itaú installment purchase, PIX sent/received, and debit',
        () {
      final store = _seedBankStore();
      addTearDown(store.dispose);

      // 1. Compra no cartão Nubank
      final nuCard = BankNotificationParser.parseRaw(
        const RawCapturedNotification(
          id: 'n1',
          packageName: 'com.nu.production',
          appName: 'Nubank',
          title: 'Compra aprovada',
          text:
              'Você comprou R\$ 49,90 em Padaria Pão Quente com seu cartão final 1234.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733950000000,
        ),
        accounts: store.accounts,
        cards: store.cards,
        categories: store.categories,
      );
      expect(nuCard, isNotNull);
      expect(nuCard!.kind, BankDraftKind.cardPurchase);
      expect(nuCard.amountCents, 4990);
      expect(nuCard.bankName, 'Nubank');
      expect(nuCard.description, 'Padaria Pão Quente');
      expect(nuCard.matchedCardId, 'card_nu');
      expect(nuCard.cardLastDigits, '1234');
      expect(nuCard.isReadyForOneTap, isTrue);

      // 2. Compra parcelada Itaú em vírgulas
      final itauCard = BankNotificationParser.parseRaw(
        const RawCapturedNotification(
          id: 'n2',
          packageName: 'com.itaucard.activity',
          appName: 'Itaú',
          title: 'Compra aprovada no cartão',
          text:
              'Compra aprovada: CARTAO FINAL 5678, MERCADO LIVRE, R\$ 1.250,00 em 5x',
          bigText: '',
          subText: '',
          postedAtMillis: 1733950100000,
        ),
        accounts: store.accounts,
        cards: store.cards,
        categories: store.categories,
      );
      expect(itauCard, isNotNull);
      expect(itauCard!.kind, BankDraftKind.cardPurchase);
      expect(itauCard.amountCents, 125000);
      expect(itauCard.installmentCount, 5);
      expect(itauCard.description, 'MERCADO LIVRE');
      expect(itauCard.matchedCardId, 'card_itau');

      // 3. PIX recebido no Inter
      final pixIn = BankNotificationParser.parseRaw(
        const RawCapturedNotification(
          id: 'n3',
          packageName: 'br.com.intermedium',
          appName: 'Inter',
          title: 'Pix recebido!',
          text: 'Você recebeu um Pix de R\$ 350,50 de Maria Oliveira.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733950200000,
        ),
        accounts: store.accounts,
        cards: store.cards,
        categories: store.categories,
      );
      expect(pixIn, isNotNull);
      expect(pixIn!.kind, BankDraftKind.income);
      expect(pixIn.amountCents, 35050);
      expect(pixIn.bankName, 'Inter');
      expect(pixIn.description, 'Pix de Maria Oliveira');
      expect(pixIn.matchedAccountId, 'acc_inter');
      expect(pixIn.isReadyForOneTap, isTrue);

      // 4. PIX enviado no Nubank
      final pixOut = BankNotificationParser.parseRaw(
        const RawCapturedNotification(
          id: 'n4',
          packageName: 'com.nu.production',
          appName: 'Nubank',
          title: 'Transferência enviada',
          text: 'Você enviou um Pix de R\$ 82,00 para Restaurante Sabor.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733950300000,
        ),
        accounts: store.accounts,
        cards: store.cards,
        categories: store.categories,
      );
      expect(pixOut, isNotNull);
      expect(pixOut!.kind, BankDraftKind.expense);
      expect(pixOut.amountCents, 8200);
      expect(pixOut.description, 'Pix para Restaurante Sabor');
      expect(pixOut.matchedAccountId, 'acc_nu');
      expect(pixOut.isReadyForOneTap, isTrue);

      // 5. Compra no débito
      final debit = BankNotificationParser.parseRaw(
        const RawCapturedNotification(
          id: 'n5',
          packageName: 'com.nu.production',
          appName: 'Nubank',
          title: 'Compra no débito aprovada',
          text: 'Compra no débito de R\$ 39,90 em Drogaria São Paulo.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733950400000,
        ),
        accounts: store.accounts,
        cards: store.cards,
        categories: store.categories,
      );
      expect(debit, isNotNull);
      expect(debit!.kind, BankDraftKind.expense);
      expect(debit.amountCents, 3990);
      expect(debit.description, 'Drogaria São Paulo');
    });

    test('rejects declined purchases, closed invoice alerts, OTP and promos',
        () {
      const noiseCases = <String>[
        'Compra negada no cartão final 1234 no valor de R\$ 200,00 em Loja X',
        'Compra recusada por limite insuficiente: R\$ 450,00',
        'Sua fatura de R\$ 1.500,00 fechou e vence hoje.',
        'Aumento de limite pré-aprovado de R\$ 5.000,00 para você!',
        'Código de verificação para login: 482910',
        'Pix agendado de R\$ 120,00 será debitado amanhã.',
      ];

      for (var i = 0; i < noiseCases.length; i++) {
        final parsed = BankNotificationParser.parseRaw(
          RawCapturedNotification(
            id: 'noise_$i',
            packageName: 'com.nu.production',
            appName: 'Nubank',
            title: 'Aviso',
            text: noiseCases[i],
            bigText: '',
            subText: '',
            postedAtMillis: 1733950500000 + i,
          ),
        );
        expect(parsed, isNull, reason: 'Should ignore: ${noiseCases[i]}');
      }
    });
  });

  group('BankNotificationDraftsController & MethodChannel bridge', () {
    test(
        'syncs queued native notifications, deduplicates, and executes 1-tap save for card and PIX',
        () async {
      const channelName =
          'br.com.financecontrol.finance_control/bank_notifications';
      const channel = MethodChannel(channelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var queuedPayload = <Map<String, Object?>>[
        {
          'id': 'raw_1',
          'packageName': 'com.nu.production',
          'appName': 'Nubank',
          'title': 'Compra aprovada',
          'text':
              'Você comprou R\$ 65,00 em Uber Trip com seu cartão final 1234.',
          'bigText': '',
          'subText': '',
          'postedAtMillis': 1733951000000,
        },
        {
          'id': 'raw_dup',
          'packageName': 'com.nu.production',
          'appName': 'Nubank',
          'title': 'Compra aprovada',
          'text':
              'Você comprou R\$ 65,00 em Uber Trip com seu cartão final 1234.',
          'bigText': '',
          'subText': '',
          'postedAtMillis': 1733951005000,
        },
        {
          'id': 'raw_2',
          'packageName': 'br.com.intermedium',
          'appName': 'Inter',
          'title': 'Pix recebido',
          'text': 'Você recebeu um Pix de R\$ 500,00 de Ana Paula.',
          'bigText': '',
          'subText': '',
          'postedAtMillis': 1733951100000,
        },
        {
          'id': 'raw_noise',
          'packageName': 'com.nu.production',
          'appName': 'Nubank',
          'title': 'Fatura fechada',
          'text': 'Sua fatura fechou no valor de R\$ 980,00.',
          'bigText': '',
          'subText': '',
          'postedAtMillis': 1733951200000,
        },
      ];
      var cancelledNotificationCount = 0;

      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getStatus':
            return {
              'hasPermission': true,
              'captureEnabled': true,
              'notifyOnCapture': true,
              'queuedCount': queuedPayload.length,
            };
          case 'consumePendingCapturedNotifications':
            final out = List<Map<String, Object?>>.from(queuedPayload);
            queuedPayload = [];
            return out;
          case 'cancelDraftNotification':
            cancelledNotificationCount++;
            return true;
          default:
            return true;
        }
      });

      final store = _seedBankStore();
      final listenerService = BankNotificationListenerService(
        channel: channel,
        isSupportedOverride: true,
      );
      final container = _createBankContainer(
        store: store,
        listenerService: listenerService,
      );

      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        container.dispose();
        store.dispose();
      });

      await container.read(accountsStreamProvider.future);
      await container.read(creditCardsStreamProvider.future);
      await container.read(categoriesStreamProvider.future);

      final ctrl =
          container.read(bankNotificationDraftsControllerProvider.notifier);
      await ctrl.refreshAndSync();

      var state = container.read(bankNotificationDraftsControllerProvider);
      expect(state.hasPermission, isTrue);
      expect(state.drafts.length, 2);

      // Confirma Pix recebido em 1 toque (mais recente vem primeiro).
      final pixDraft = state.drafts.firstWhere(
        (d) => d.kind == BankDraftKind.income,
      );
      final okPix = await ctrl.confirmDraftOneTap(pixDraft);
      expect(okPix, isTrue);
      expect(store.createdTransactions.length, 1);
      expect(store.createdTransactions.first.kind, TransactionKind.income);
      expect(store.createdTransactions.first.amountCents, 50000);
      expect(store.createdTransactions.first.accountId, 'acc_inter');

      // Confirma compra no cartão em 1 toque.
      state = container.read(bankNotificationDraftsControllerProvider);
      expect(state.drafts.length, 1);
      final cardDraft = state.drafts.single;
      final okCard = await ctrl.confirmDraftOneTap(cardDraft);
      expect(okCard, isTrue);
      expect(store.createdCardPurchases.length, 1);
      expect(store.createdCardPurchases.first['cardId'], 'card_nu');
      expect(store.createdCardPurchases.first['totalAmountCents'], 6500);
      expect(cancelledNotificationCount, greaterThan(0));

      // Se a mesma notificação for reentregue pelo Android, fingerprint processado ignora.
      queuedPayload = [
        {
          'id': 'raw_1_again',
          'packageName': 'com.nu.production',
          'appName': 'Nubank',
          'title': 'Compra aprovada',
          'text':
              'Você comprou R\$ 65,00 em Uber Trip com seu cartão final 1234.',
          'bigText': '',
          'subText': '',
          'postedAtMillis': 1733951300000,
        },
      ];
      await ctrl.refreshAndSync();
      expect(
        container.read(bankNotificationDraftsControllerProvider).drafts,
        isEmpty,
      );
    });
  });

  group('NotificationsPage Bank Drafts 1-Tap Widget Tests (360x780)', () {
    testWidgets(
        'renders setup + pending bank drafts cleanly at 360x780 and confirms in 1 tap or after quick edit',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final store = _seedBankStore();
      final listenerService = BankNotificationListenerService(
        isSupportedOverride: true,
      );
      final container = _createBankContainer(
        store: store,
        listenerService: listenerService,
      );

      addTearDown(() {
        container.dispose();
        store.dispose();
      });

      await container.read(accountsStreamProvider.future);
      await container.read(creditCardsStreamProvider.future);
      await container.read(categoriesStreamProvider.future);

      final ctrl =
          container.read(bankNotificationDraftsControllerProvider.notifier);
      await ctrl.ingestRawNotificationForTesting(
        const RawCapturedNotification(
          id: 'w1',
          packageName: 'com.nu.production',
          appName: 'Nubank',
          title: 'Compra aprovada',
          text: 'Você comprou R\$ 49,90 em Padaria Central com cartão final 1234.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733952000000,
        ),
      );
      await ctrl.ingestRawNotificationForTesting(
        const RawCapturedNotification(
          id: 'w2',
          packageName: 'com.nu.production',
          appName: 'Nubank',
          title: 'Pix enviado',
          text: 'Você enviou um Pix de R\$ 110,00 para João Pedro.',
          bigText: '',
          subText: '',
          postedAtMillis: 1733952100000,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const NotificationsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rascunhos detectados (2)'), findsOneWidget);
      expect(find.text('Pix para João Pedro'), findsOneWidget);
      expect(find.text('Padaria Central'), findsOneWidget);

      // 1-tap Confirm no primeiro item (PIX enviado -> Despesa em conta).
      await tester.ensureVisible(find.text('Confirmar').first);
      await tester.tap(find.text('Confirmar').first);
      await tester.pumpAndSettle();

      expect(store.createdTransactions.length, 1);
      expect(store.createdTransactions.first.amountCents, 11000);
      expect(store.createdTransactions.first.kind, TransactionKind.expense);
      expect(find.text('Rascunhos detectados (1)'), findsOneWidget);

      // Editar antes de confirmar no segundo item (Compra no cartão).
      await tester.ensureVisible(find.text('Editar').first);
      await tester.tap(find.text('Editar').first);
      await tester.pumpAndSettle();

      expect(find.text('Revisar rascunho bancário'), findsOneWidget);
      await tester.tap(find.text('Confirmar e salvar'));
      await tester.pumpAndSettle();

      expect(store.createdCardPurchases.length, 1);
      expect(store.createdCardPurchases.first['totalAmountCents'], 4990);
      expect(
        container.read(bankNotificationDraftsControllerProvider).drafts,
        isEmpty,
      );

      // Rola até o card de configuração do leitor Android.
      await tester.scrollUntilVisible(
        find.text('Leitura de notificações bancárias (Android)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Leitura de notificações bancárias (Android)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
