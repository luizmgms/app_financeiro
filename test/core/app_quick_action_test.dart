import 'dart:async';

import 'package:finance_control/app/app.dart';
import 'package:finance_control/core/services/app_quick_action_service.dart';
import 'package:finance_control/core/services/firebase_bootstrap_service.dart';
import 'package:finance_control/core/services/local_storage_service.dart';
import 'package:finance_control/features/accounts/application/providers/account_providers.dart';
import 'package:finance_control/features/accounts/domain/entities/account_entity.dart';
import 'package:finance_control/features/accounts/domain/repositories/account_repository.dart';
import 'package:finance_control/features/ai_assistant/application/providers/ai_providers.dart';
import 'package:finance_control/features/ai_assistant/data/datasources/media_input_service.dart';
import 'package:finance_control/features/ai_assistant/domain/entities/ai_message.dart';
import 'package:finance_control/features/ai_assistant/domain/entities/ai_quota_status.dart';
import 'package:finance_control/features/ai_assistant/domain/entities/ai_transaction_suggestion.dart';
import 'package:finance_control/features/ai_assistant/domain/repositories/ai_repository.dart';
import 'package:finance_control/features/authentication/application/providers/auth_providers.dart';
import 'package:finance_control/features/authentication/domain/entities/auth_user.dart';
import 'package:finance_control/features/authentication/domain/repositories/auth_repository.dart';
import 'package:finance_control/features/categories/application/providers/category_providers.dart';
import 'package:finance_control/features/categories/domain/entities/category_entity.dart';
import 'package:finance_control/features/categories/domain/repositories/category_repository.dart';
import 'package:finance_control/features/profile/application/providers/profile_providers.dart';
import 'package:finance_control/features/profile/domain/entities/user_profile.dart';
import 'package:finance_control/features/profile/domain/repositories/profile_repository.dart';
import 'package:finance_control/features/transactions/application/providers/transaction_providers.dart';
import 'package:finance_control/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finance_control/features/transactions/domain/repositories/transaction_repository.dart';
import 'package:finance_control/features/transactions/presentation/widgets/transaction_form_dialog.dart';
import 'package:finance_control/shared/providers/app_bootstrap_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeQuickMediaInputService implements MediaInputService {
  int pickDocumentCalls = 0;
  PickedReceiptImage? documentResult;

  @override
  bool get supportsCameraCapture => true;

  @override
  Future<PickedReceiptImage?> captureFromCamera() async => null;

  @override
  Future<PickedReceiptImage?> pickFromGallery() async => null;

  @override
  Future<PickedReceiptImage?> pickDocument() async {
    pickDocumentCalls++;
    return documentResult;
  }
}

class _FakeQuickAiRepository implements AiRepository {
  @override
  Future<AiStatusResult> fetchStatus() async => const AiStatusResult(
        quota: AiQuotaStatus(dailyLimit: 60, dailyUsed: 0, remainingToday: 60),
        modelName: 'gemini-3.8-flash',
        aiAssistantEnabled: true,
        aiShareFinancialContext: true,
      );

  @override
  Future<AiChatResult> sendTextPrompt({
    required String prompt,
    List<AiMessage> history = const [],
    List<String> availableCategories = const [],
    List<String> availableAccounts = const [],
    List<String> availableCards = const [],
  }) =>
      throw UnimplementedError();

  @override
  Future<AiChatResult> analyzeReceiptImage({
    required List<int> imageBytes,
    required String mimeType,
    String? caption,
    List<String> availableCategories = const [],
    List<String> availableAccounts = const [],
    List<String> availableCards = const [],
  }) async {
    return AiChatResult(
      quota: const AiQuotaStatus(
        dailyLimit: 60,
        dailyUsed: 1,
        remainingToday: 59,
      ),
      message: AiMessage(
        id: 'ai_quick_receipt',
        role: AiMessageRole.assistant,
        content: 'Comprovante em PDF analisado.',
        createdAt: DateTime(2026, 12, 11),
        suggestion: AiTransactionSuggestion(
          success: true,
          transactionType: 'expense',
          description: 'Pagamento PIX Teste',
          amountCents: 4250,
          currency: 'BRL',
          date: DateTime(2026, 12, 11),
          categorySuggestion: 'Alimentação',
        ),
      ),
    );
  }
}

class _QuickFakeAuthRepository implements AuthRepository {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUser(
      uid: 'u1',
      email: email,
      displayName: 'Luiz',
      emailVerified: true,
      isApproved: true,
      providerIds: const ['password'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUser> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthUser> signInWithGoogle() => throw UnimplementedError();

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
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }

  void dispose() => _controller.close();
}

class _QuickFakeProfileRepo implements ProfileRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(null);

  @override
  Future<UserProfile> ensureProfile({required AuthUser user}) async {
    final now = DateTime(2026, 12, 11);
    return UserProfile(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {}

  @override
  Future<void> deleteUserData(String uid) async {}
}

class _QuickEmptyCategoryRepo implements CategoryRepository {
  @override
  Stream<List<CategoryEntity>> watchCategories(String userId) =>
      Stream.value(const <CategoryEntity>[]);

  @override
  Future<void> seedDefaultCategoriesIfNeeded(String userId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuickEmptyAccountRepo implements AccountRepository {
  @override
  Stream<List<AccountEntity>> watchAccounts(String userId) =>
      Stream.value(const <AccountEntity>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuickEmptyTransactionRepo implements TransactionRepository {
  @override
  Stream<List<TransactionEntity>> watchTransactions(String userId) =>
      Stream.value(const <TransactionEntity>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await initializeDateFormatting('en_US');
  });

  group('AppQuickAction & AppQuickActionService', () {
    test('fromWire parses supported quick actions case-insensitively', () {
      expect(
        AppQuickAction.fromWire('new_expense'),
        AppQuickAction.newExpense,
      );
      expect(
        AppQuickAction.fromWire('  AI_CHAT '),
        AppQuickAction.aiChat,
      );
      expect(
        AppQuickAction.fromWire('send_receipt'),
        AppQuickAction.sendReceipt,
      );
      expect(AppQuickAction.fromWire(''), isNull);
      expect(AppQuickAction.fromWire(null), isNull);
      expect(AppQuickAction.fromWire('unknown'), isNull);
    });

    test('consumes initial quick action and receives onQuickAction stream events',
        () async {
      const channelName = 'br.com.financecontrol.finance_control/quick_actions';
      const channel = MethodChannel(channelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'consumeInitialQuickAction') {
          return 'new_expense';
        }
        return null;
      });

      final service = AppQuickActionService(
        channel: channel,
        isSupportedOverride: true,
      );
      addTearDown(() {
        service.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      });

      final initial = await service.consumeInitialQuickAction();
      expect(initial, AppQuickAction.newExpense);

      final received = <AppQuickAction>[];
      final sub = service.quickActionsStream.listen(received.add);
      addTearDown(sub.cancel);

      const codec = StandardMethodCodec();
      final encodedCall = codec.encodeMethodCall(
        const MethodCall('onQuickAction', 'send_receipt'),
      );
      await messenger.handlePlatformMessage(
        channelName,
        encodedCall,
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);

      expect(received, [AppQuickAction.sendReceipt]);
    });
  });

  group('FinanceControlApp Quick Action navigation flows', () {
    testWidgets(
        'executes new_expense (cold & cached), ai_chat, and send_receipt without overflow at 360x780',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mediaService = _FakeQuickMediaInputService()
        ..documentResult = PickedReceiptImage(
          bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
          mimeType: 'application/pdf',
          fileName: 'comprovante_atalho.pdf',
        );

      final container = ProviderContainer(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState.awaitingConfiguration(),
              localStorageInitialized: false,
            ),
          ),
          mediaInputServiceProvider.overrideWithValue(mediaService),
          aiRepositoryProvider.overrideWithValue(_FakeQuickAiRepository()),
        ],
      );
      container.read(pendingQuickActionProvider.notifier).state =
          AppQuickAction.newExpense;
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceControlApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Cold start em Nova despesa -> abre Movimentações + diálogo Nova movimentação.
      expect(container.read(pendingQuickActionProvider), isNull);
      expect(container.read(pendingTransactionFormKindProvider), isNull);
      expect(find.byType(TransactionFormDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TransactionFormDialog),
          matching: find.text('Nova movimentação'),
        ),
        findsOneWidget,
      );
      expect(find.text('Despesa'), findsWidgets);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionFormDialog), findsNothing);

      // 2. Navega para Início mantendo Movimentações em cache no IndexedStack e reaciona Nova despesa.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Início'),
        ),
      );
      await tester.pumpAndSettle();

      container.read(pendingQuickActionProvider.notifier).state =
          AppQuickAction.newExpense;
      await tester.pumpAndSettle();

      expect(find.byType(TransactionFormDialog), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // 3. Falar com a IA -> abre Assistente Financeiro IA sem abrir bottom sheet.
      container.read(pendingQuickActionProvider.notifier).state =
          AppQuickAction.aiChat;
      await tester.pumpAndSettle();

      expect(find.text('Assistente Financeiro IA'), findsOneWidget);
      expect(find.text('Enviar comprovante para a IA'), findsNothing);

      await tester.tap(find.byType(BackButtonIcon));
      await tester.pumpAndSettle();

      // 4. Enviar comprovante -> abre Assistente Financeiro IA + bottom sheet de fontes (Câmera, Galeria, PDF).
      container.read(pendingQuickActionProvider.notifier).state =
          AppQuickAction.sendReceipt;
      await tester.pumpAndSettle();

      expect(find.text('Assistente Financeiro IA'), findsOneWidget);
      expect(find.text('Enviar comprovante para a IA'), findsOneWidget);
      expect(find.text('Tirar foto (Câmera)'), findsOneWidget);
      expect(find.text('Imagem da galeria'), findsOneWidget);
      expect(find.text('Selecionar documento PDF'), findsOneWidget);

      await tester.tap(find.text('Selecionar documento PDF'));
      await tester.pumpAndSettle();

      expect(mediaService.pickDocumentCalls, 1);
      expect(find.text('Pagamento PIX Teste'), findsOneWidget);
      expect(find.text('comprovante_atalho.pdf'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'holds pending quick action while unauthenticated and opens Nova despesa after login',
        (tester) async {
      final authRepo = _QuickFakeAuthRepository();
      final profileRepo = _QuickFakeProfileRepo();
      addTearDown(authRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Conectado.',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          categoryRepositoryProvider.overrideWithValue(_QuickEmptyCategoryRepo()),
          accountRepositoryProvider.overrideWithValue(_QuickEmptyAccountRepo()),
          transactionRepositoryProvider.overrideWithValue(
            _QuickEmptyTransactionRepo(),
          ),
        ],
      );
      container.read(pendingQuickActionProvider.notifier).state =
          AppQuickAction.newExpense;
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceControlApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Enquanto não autenticado, mantém o atalho pendente e exibe LoginPage.
      expect(find.text('Entrar na conta'), findsOneWidget);
      expect(container.read(pendingQuickActionProvider), AppQuickAction.newExpense);
      expect(find.byType(TransactionFormDialog), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'E-mail'),
        'luiz@financecontrol.app',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Senha'),
        '123456',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();

      expect(container.read(pendingQuickActionProvider), isNull);
      expect(find.byType(TransactionFormDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
