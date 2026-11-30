import 'dart:async';

import 'package:finance_control/core/errors/failures.dart';
import 'package:finance_control/core/routes/app_router.dart';
import 'package:finance_control/core/routes/app_routes.dart';
import 'package:finance_control/core/services/local_storage_service.dart';
import 'package:finance_control/features/authentication/application/controllers/auth_controller.dart';
import 'package:finance_control/features/authentication/application/providers/auth_providers.dart';
import 'package:finance_control/features/authentication/domain/entities/allowed_email_entry.dart';
import 'package:finance_control/features/authentication/domain/entities/auth_user.dart';
import 'package:finance_control/features/authentication/domain/repositories/access_control_repository.dart';
import 'package:finance_control/features/authentication/domain/repositories/auth_repository.dart';
import 'package:finance_control/features/profile/application/controllers/profile_controller.dart';
import 'package:finance_control/features/profile/application/providers/profile_providers.dart';
import 'package:finance_control/features/profile/domain/entities/user_profile.dart';
import 'package:finance_control/features/profile/domain/repositories/profile_repository.dart';
import 'package:finance_control/shared/providers/app_bootstrap_provider.dart';
import 'package:finance_control/shared/providers/locale_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  final List<String> callLog = [];
  final StreamController<AuthUser?> _controller =
      StreamController<AuthUser?>.broadcast();
  AuthUser? _user;
  bool shouldFailLogin = false;
  bool registerAsVerified = true;

  @override
  Stream<AuthUser?> authStateChanges() => _controller.stream;

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    callLog.add('signInWithEmail');
    if (shouldFailLogin) {
      throw const AuthFailure('E-mail ou senha incorretos.');
    }
    _user = AuthUser(
      uid: 'uid-1',
      email: email,
      displayName: 'Maria Silva',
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
    callLog.add('registerWithEmail');
    _user = AuthUser(
      uid: 'uid-2',
      email: email,
      displayName: name,
      emailVerified: registerAsVerified,
      isApproved: true,
      providerIds: const ['password'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    callLog.add('signInWithGoogle');
    _user = const AuthUser(
      uid: 'uid-google',
      email: 'google@teste.com',
      displayName: 'Conta Google',
      emailVerified: true,
      isApproved: true,
      providerIds: ['google.com'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    callLog.add('sendPasswordResetEmail');
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    callLog.add('updateDisplayName');
    if (_user != null) {
      _user = AuthUser(
        uid: _user!.uid,
        email: _user!.email,
        displayName: displayName,
        providerIds: _user!.providerIds,
      );
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    callLog.add('changePassword');
  }

  @override
  Future<void> reauthenticateWithPassword(String currentPassword) async {
    callLog.add('reauthenticateWithPassword');
  }

  @override
  Future<void> deleteCurrentAuthUser() async {
    callLog.add('deleteCurrentAuthUser');
    _user = null;
    _controller.add(null);
  }

  @override
  Future<void> signOut() async {
    callLog.add('signOut');
    _user = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class _FakeAccessControlRepository implements AccessControlRepository {
  _FakeAccessControlRepository(this.callLog, this.authRepo);

  final List<String> callLog;
  final _FakeAuthRepository authRepo;
  bool nextReloadVerified = false;
  bool nextReloadApproved = true;

  @override
  Future<void> sendEmailVerification() async {
    callLog.add('sendEmailVerification');
  }

  @override
  Future<AuthUser?> reloadAndRefreshSession() async {
    callLog.add('reloadAndRefreshSession');
    final current = authRepo.currentUser;
    if (current == null) return null;
    final updated = AuthUser(
      uid: current.uid,
      email: current.email,
      displayName: current.displayName,
      emailVerified: nextReloadVerified,
      isApproved: nextReloadApproved,
      isAdmin: current.isAdmin,
      providerIds: current.providerIds,
    );
    authRepo._user = updated;
    authRepo._controller.add(updated);
    return updated;
  }

  @override
  Stream<List<AllowedEmailEntry>> watchAllowedEmails() =>
      Stream.value(const []);

  @override
  Future<void> upsertAllowedEmail({
    required String email,
    required String role,
    required bool enabled,
    String? notes,
  }) async {
    callLog.add('upsertAllowedEmail:$email');
  }

  @override
  Future<void> deleteAllowedEmail({required String email}) async {
    callLog.add('deleteAllowedEmail:$email');
  }
}

class _FakeProfileRepository implements ProfileRepository {
  _FakeProfileRepository(this.sharedLog);

  final List<String> sharedLog;
  UserProfile? savedProfile;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(savedProfile);

  @override
  Future<UserProfile> ensureProfile({required AuthUser user}) async {
    sharedLog.add('ensureProfile');
    final now = DateTime(2026, 11, 16);
    savedProfile ??= UserProfile(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      createdAt: now,
      updatedAt: now,
    );
    return savedProfile!;
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {
    sharedLog.add('updateProfile');
    savedProfile = profile;
  }

  @override
  Future<void> deleteUserData(String uid) async {
    sharedLog.add('deleteUserData');
    savedProfile = null;
  }
}

void main() {
  group('resolveAuthRedirect', () {
    test('does not redirect when Firebase is not configured yet', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: false,
          isAuthenticated: false,
          isAuthLoading: false,
          currentLocation: AppRoutes.dashboard,
        ),
        isNull,
      );
    });

    test('redirects unauthenticated users to /login when Firebase is ready', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: false,
          isAuthLoading: false,
          currentLocation: AppRoutes.dashboard,
        ),
        AppRoutes.login,
      );

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: false,
          isAuthLoading: false,
          currentLocation: AppRoutes.register,
        ),
        isNull,
      );
    });

    test('redirects authenticated users away from public auth routes', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          currentLocation: AppRoutes.login,
        ),
        AppRoutes.dashboard,
      );
    });

    test('redirects unverified or unapproved users to /verify-email', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          isEmailVerified: false,
          isApproved: true,
          currentLocation: AppRoutes.dashboard,
        ),
        AppRoutes.verifyEmail,
      );

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          isEmailVerified: true,
          isApproved: false,
          currentLocation: AppRoutes.dashboard,
        ),
        AppRoutes.verifyEmail,
      );

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          isEmailVerified: false,
          isApproved: true,
          currentLocation: AppRoutes.verifyEmail,
        ),
        isNull,
      );
    });

    test('guards admin route /settings/allowed-emails for non-admin users', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          isEmailVerified: true,
          isApproved: true,
          isAdmin: false,
          currentLocation: AppRoutes.allowedEmails,
        ),
        AppRoutes.settings,
      );

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthenticated: true,
          isAuthLoading: false,
          isEmailVerified: true,
          isApproved: true,
          isAdmin: true,
          currentLocation: AppRoutes.allowedEmails,
        ),
        isNull,
      );
    });
  });

  group('AuthController & ProfileController', () {
    late _FakeAuthRepository authRepo;
    late _FakeAccessControlRepository accessRepo;
    late _FakeProfileRepository profileRepo;
    late ProviderContainer container;

    setUp(() {
      authRepo = _FakeAuthRepository();
      accessRepo = _FakeAccessControlRepository(authRepo.callLog, authRepo);
      profileRepo = _FakeProfileRepository(authRepo.callLog);
      container = ProviderContainer(
        overrides: [
          localStorageServiceProvider.overrideWithValue(LocalStorageService()),
          authRepositoryProvider.overrideWithValue(authRepo),
          accessControlRepositoryProvider.overrideWithValue(accessRepo),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      authRepo.dispose();
    });

    test('registerWithEmail creates auth user and ensures Firestore profile',
        () async {
      final ok = await container
          .read(authControllerProvider.notifier)
          .registerWithEmail(
            name: 'Carlos Souza',
            email: 'carlos@teste.com',
            password: 'password123',
          );

      expect(ok, isTrue);
      expect(authRepo.callLog, ['registerWithEmail', 'ensureProfile']);
      expect(profileRepo.savedProfile?.displayName, 'Carlos Souza');
    });

    test(
        'registerWithEmail sends verification and skips ensureProfile when email is unverified',
        () async {
      authRepo.registerAsVerified = false;
      final ok = await container
          .read(authControllerProvider.notifier)
          .registerWithEmail(
            name: 'Luiz Pendente',
            email: 'luiz.sousa@tre-pi.jus.br',
            password: 'password123',
          );

      expect(ok, isTrue);
      expect(authRepo.callLog, ['registerWithEmail', 'sendEmailVerification']);
      expect(profileRepo.savedProfile, isNull);

      accessRepo.nextReloadVerified = false;
      final refreshedBeforeVerify = await container
          .read(authControllerProvider.notifier)
          .refreshVerificationAndAccess();
      expect(refreshedBeforeVerify, isFalse);
      expect(
        container.read(authControllerProvider).errorMessage,
        contains('não verificado'),
      );

      accessRepo.nextReloadVerified = true;
      final refreshedAfterVerify = await container
          .read(authControllerProvider.notifier)
          .refreshVerificationAndAccess();
      expect(refreshedAfterVerify, isTrue);
      expect(profileRepo.savedProfile?.email, 'luiz.sousa@tre-pi.jus.br');
    });

    test('signInWithEmail surfaces AuthFailure message cleanly', () async {
      authRepo.shouldFailLogin = true;
      final ok = await container
          .read(authControllerProvider.notifier)
          .signInWithEmail(
            email: 'err@teste.com',
            password: 'wrong',
          );

      expect(ok, isFalse);
      expect(
        container.read(authControllerProvider).errorMessage,
        'E-mail ou senha incorretos.',
      );
    });

    test('updateProfile saves preferences and updates localeProvider',
        () async {
      await container.read(authControllerProvider.notifier).signInWithEmail(
            email: 'maria@teste.com',
            password: 'password123',
          );

      final initialProfile = profileRepo.savedProfile!;
      final updatedOk = await container
          .read(profileControllerProvider.notifier)
          .updateProfile(
            currentProfile: initialProfile,
            displayName: 'Maria Atualizada',
            defaultCurrency: 'USD',
            localeCode: 'en_US',
            monthStartDay: 15,
          );

      expect(updatedOk, isTrue);
      expect(profileRepo.savedProfile?.defaultCurrency, 'USD');
      expect(profileRepo.savedProfile?.monthStartDay, 15);
      expect(container.read(localeProvider), const Locale('en', 'US'));
    });

    test('deleteAccount removes Firestore data BEFORE deleting Auth user',
        () async {
      await container.read(authControllerProvider.notifier).signInWithEmail(
            email: 'maria@teste.com',
            password: 'password123',
          );
      authRepo.callLog.clear();

      final deleted = await container
          .read(profileControllerProvider.notifier)
          .deleteAccount(currentPassword: 'password123');

      expect(deleted, isTrue);
      expect(authRepo.callLog, [
        'reauthenticateWithPassword',
        'deleteUserData',
        'deleteCurrentAuthUser',
      ]);
      expect(profileRepo.savedProfile, isNull);
    });
  });
}
