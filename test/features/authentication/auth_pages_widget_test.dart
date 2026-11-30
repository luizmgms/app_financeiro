import 'dart:async';

import 'package:finance_control/app/app.dart';
import 'package:finance_control/core/services/firebase_bootstrap_service.dart';
import 'package:finance_control/core/services/local_storage_service.dart';
import 'package:finance_control/features/accounts/application/providers/account_providers.dart';
import 'package:finance_control/features/accounts/domain/entities/account_entity.dart';
import 'package:finance_control/features/accounts/domain/repositories/account_repository.dart';
import 'package:finance_control/features/authentication/application/providers/auth_providers.dart';
import 'package:finance_control/features/authentication/domain/entities/allowed_email_entry.dart';
import 'package:finance_control/features/authentication/domain/entities/auth_user.dart';
import 'package:finance_control/features/authentication/domain/repositories/access_control_repository.dart';
import 'package:finance_control/features/authentication/domain/repositories/auth_repository.dart';
import 'package:finance_control/features/authentication/presentation/pages/allowed_emails_page.dart';
import 'package:finance_control/features/categories/application/providers/category_providers.dart';
import 'package:finance_control/features/categories/domain/entities/category_entity.dart';
import 'package:finance_control/features/categories/domain/repositories/category_repository.dart';
import 'package:finance_control/features/profile/application/providers/profile_providers.dart';
import 'package:finance_control/features/profile/domain/entities/user_profile.dart';
import 'package:finance_control/features/profile/domain/repositories/profile_repository.dart';
import 'package:finance_control/features/transactions/application/providers/transaction_providers.dart';
import 'package:finance_control/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finance_control/features/transactions/domain/repositories/transaction_repository.dart';
import 'package:finance_control/shared/providers/app_bootstrap_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _WidgetFakeAuthRepository implements AuthRepository {
  _WidgetFakeAuthRepository({AuthUser? initialUser}) : _user = initialUser;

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
      displayName: 'Usuário Teste',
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
  }) async {
    _user = AuthUser(
      uid: 'u1',
      email: email,
      displayName: name,
      emailVerified: true,
      isApproved: true,
      providerIds: const ['password'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUser> signInWithGoogle() async => throw UnimplementedError();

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
  Future<void> deleteCurrentAuthUser() async {
    _user = null;
    _controller.add(null);
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }

  void dispose() => _controller.close();
}

class _WidgetFakeProfileRepository implements ProfileRepository {
  UserProfile? _profile;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_profile);

  @override
  Future<UserProfile> ensureProfile({required AuthUser user}) async {
    final now = DateTime(2026, 11, 16);
    _profile ??= UserProfile(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      createdAt: now,
      updatedAt: now,
    );
    return _profile!;
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {
    _profile = profile;
  }

  @override
  Future<void> deleteUserData(String uid) async {
    _profile = null;
  }
}

class _WidgetFakeAccessControlRepository implements AccessControlRepository {
  final List<AllowedEmailEntry> entries = [
    const AllowedEmailEntry(
      email: 'luiz.mg.ms@gmail.com',
      role: 'admin',
      enabled: true,
      notes: 'Administrador principal',
    ),
    const AllowedEmailEntry(
      email: 'luiz.mg@hotmail.com',
      role: 'user',
      enabled: true,
      notes: 'Pré-aprovado inicialmente',
    ),
  ];

  final _controller = StreamController<List<AllowedEmailEntry>>.broadcast();
  bool verificationResent = false;

  @override
  Future<void> sendEmailVerification() async {
    verificationResent = true;
  }

  @override
  Future<AuthUser?> reloadAndRefreshSession() async => null;

  @override
  Stream<List<AllowedEmailEntry>> watchAllowedEmails() async* {
    yield List<AllowedEmailEntry>.of(entries);
    yield* _controller.stream;
  }

  @override
  Future<void> upsertAllowedEmail({
    required String email,
    required String role,
    required bool enabled,
    String? notes,
  }) async {
    final normalized = email.trim().toLowerCase();
    entries.removeWhere((item) => item.email == normalized);
    entries.add(
      AllowedEmailEntry(
        email: normalized,
        role: role,
        enabled: enabled,
        notes: notes,
      ),
    );
    _controller.add(List<AllowedEmailEntry>.of(entries));
  }

  @override
  Future<void> deleteAllowedEmail({required String email}) async {
    final normalized = email.trim().toLowerCase();
    entries.removeWhere((item) => item.email == normalized);
    _controller.add(List<AllowedEmailEntry>.of(entries));
  }

  void dispose() => _controller.close();
}

class _WidgetEmptyCategoryRepo implements CategoryRepository {
  @override
  Stream<List<CategoryEntity>> watchCategories(String userId) =>
      Stream.value(const <CategoryEntity>[]);

  @override
  Future<void> seedDefaultCategoriesIfNeeded(String userId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WidgetEmptyAccountRepo implements AccountRepository {
  @override
  Stream<List<AccountEntity>> watchAccounts(String userId) =>
      Stream.value(const <AccountEntity>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WidgetEmptyTransactionRepo implements TransactionRepository {
  @override
  Stream<List<TransactionEntity>> watchTransactions(String userId) =>
      Stream.value(const <TransactionEntity>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await initializeDateFormatting('en_US');
  });

  testWidgets(
      'Redirects unauthenticated user to LoginPage when Firebase is connected and allows login',
      (tester) async {
    final authRepo = _WidgetFakeAuthRepository();
    final profileRepo = _WidgetFakeProfileRepository();
    addTearDown(authRepo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Firebase conectado.',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          categoryRepositoryProvider.overrideWithValue(_WidgetEmptyCategoryRepo()),
          accountRepositoryProvider.overrideWithValue(_WidgetEmptyAccountRepo()),
          transactionRepositoryProvider.overrideWithValue(
            _WidgetEmptyTransactionRepo(),
          ),
        ],
        child: const FinanceControlApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entrar na conta'), findsOneWidget);

    // Testa validação de formulário vazio.
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);

    // Preenche credenciais válidas e entra no Dashboard.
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

    expect(find.text('Olá, Usuário Teste'), findsOneWidget);
  });

  testWidgets('Authenticated user can open ProfilePage and edit profile',
      (tester) async {
    const initialUser = AuthUser(
      uid: 'u1',
      email: 'luiz@financecontrol.app',
      displayName: 'Luiz',
      emailVerified: true,
      isApproved: true,
      providerIds: ['password'],
    );
    final authRepo = _WidgetFakeAuthRepository(initialUser: initialUser);
    final profileRepo = _WidgetFakeProfileRepository();
    addTearDown(authRepo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Firebase conectado.',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          categoryRepositoryProvider.overrideWithValue(_WidgetEmptyCategoryRepo()),
          accountRepositoryProvider.overrideWithValue(_WidgetEmptyAccountRepo()),
          transactionRepositoryProvider.overrideWithValue(
            _WidgetEmptyTransactionRepo(),
          ),
        ],
        child: const FinanceControlApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();

    expect(find.text('Perfil do Usuário'), findsOneWidget);
    expect(find.text('luiz@financecontrol.app'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome completo'),
      'Luiz Fernando',
    );
    await tester.ensureVisible(find.text('Salvar alterações'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar alterações'));
    await tester.pumpAndSettle();

    expect(
      find.text('Perfil e preferências atualizados com sucesso.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Unverified user is redirected to VerifyEmailPage and can resend verification link',
      (tester) async {
    const unverifiedUser = AuthUser(
      uid: 'u-unverified',
      email: 'luiz.sousa@tre-pi.jus.br',
      displayName: 'Luiz',
      emailVerified: false,
      isApproved: true,
      providerIds: ['password'],
    );
    final authRepo = _WidgetFakeAuthRepository(initialUser: unverifiedUser);
    final accessRepo = _WidgetFakeAccessControlRepository();
    addTearDown(authRepo.dispose);
    addTearDown(accessRepo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Firebase conectado.',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          accessControlRepositoryProvider.overrideWithValue(accessRepo),
          profileRepositoryProvider
              .overrideWithValue(_WidgetFakeProfileRepository()),
          categoryRepositoryProvider
              .overrideWithValue(_WidgetEmptyCategoryRepo()),
          accountRepositoryProvider.overrideWithValue(_WidgetEmptyAccountRepo()),
          transactionRepositoryProvider.overrideWithValue(
            _WidgetEmptyTransactionRepo(),
          ),
        ],
        child: const FinanceControlApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Confirme seu e-mail'), findsOneWidget);
    expect(find.text('luiz.sousa@tre-pi.jus.br'), findsOneWidget);

    await tester.tap(find.text('Reenviar e-mail de verificação'));
    await tester.pumpAndSettle();
    expect(accessRepo.verificationResent, isTrue);
    expect(find.textContaining('Enviamos um novo link'), findsOneWidget);
  });

  testWidgets('Admin can view and add pre-approved emails on AllowedEmailsPage',
      (tester) async {
    const adminUser = AuthUser(
      uid: 'u-admin',
      email: 'luiz.mg.ms@gmail.com',
      displayName: 'Luiz Admin',
      emailVerified: true,
      isApproved: true,
      isAdmin: true,
      providerIds: ['google.com'],
    );
    final accessRepo = _WidgetFakeAccessControlRepository();
    addTearDown(accessRepo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appBootstrapStateProvider.overrideWithValue(
            const AppBootstrapState(
              firebase: FirebaseBootstrapState(
                status: FirebaseConnectionStatus.connected,
                message: 'Firebase conectado.',
                projectId: 'finance-test',
              ),
              localStorageInitialized: true,
            ),
          ),
          currentAuthUserProvider.overrideWithValue(adminUser),
          accessControlRepositoryProvider.overrideWithValue(accessRepo),
        ],
        child: const MaterialApp(home: AllowedEmailsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('luiz.mg.ms@gmail.com'), findsOneWidget);
    expect(find.text('luiz.mg@hotmail.com'), findsOneWidget);

    await tester.tap(find.text('Autorizar e-mail'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'E-mail autorizado'),
      'novo.usuario@teste.com',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();

    expect(find.text('novo.usuario@teste.com'), findsOneWidget);
  });
}
