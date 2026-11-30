import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/utils/platform_info.dart';
import '../../domain/entities/auth_user.dart';

/// Fonte de dados remota conectada ao Firebase Authentication e Google Sign-In.
class FirebaseAuthDatasource {
  FirebaseAuthDatasource({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
  })  : _firebaseAuth = firebaseAuth,
        _googleSignIn = googleSignIn;

  final FirebaseAuth? _firebaseAuth;
  final GoogleSignIn? _googleSignIn;
  final Map<String, ({bool isApproved, bool isAdmin})> _claimsCache = {};

  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  GoogleSignIn get _google => _googleSignIn ?? GoogleSignIn();

  Stream<AuthUser?> authStateChanges() {
    return _auth.idTokenChanges().asyncMap(
          (user) => mapUserWithClaims(user),
        );
  }

  AuthUser? get currentUser {
    final user = _auth.currentUser;
    if (user == null) return null;
    final cached = _claimsCache[user.uid];
    return _mapUser(
      user,
      isApproved: cached?.isApproved ?? false,
      isAdmin: cached?.isAdmin ?? false,
    );
  }

  Future<AuthUser?> mapUserWithClaims(
    User? user, {
    bool forceRefresh = false,
  }) async {
    if (user == null) return null;
    var isApproved = false;
    var isAdmin = false;
    try {
      final tokenResult = await user.getIdTokenResult(forceRefresh);
      final claims = tokenResult.claims ?? const <String, dynamic>{};
      isApproved = claims['approved'] == true;
      isAdmin = claims['role'] == 'admin';
      _claimsCache[user.uid] = (isApproved: isApproved, isAdmin: isAdmin);
    } catch (_) {
      final cached = _claimsCache[user.uid];
      isApproved = cached?.isApproved ?? false;
      isAdmin = cached?.isAdmin ?? false;
    }
    return _mapUser(user, isApproved: isApproved, isAdmin: isAdmin);
  }

  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Nenhum usuário autenticado.');
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<AuthUser?> reloadAndRefreshSession() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      await user.reload();
      return await mapUserWithClaims(_auth.currentUser, forceRefresh: true);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = await mapUserWithClaims(credential.user);
      if (user == null) {
        throw const AuthFailure('Não foi possível obter os dados da sessão.');
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<AuthUser> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        throw const AuthFailure('Erro ao criar usuário no Firebase Auth.');
      }
      await firebaseUser.updateDisplayName(name.trim());
      await firebaseUser.reload();
      final refreshed = await mapUserWithClaims(
        _auth.currentUser ?? firebaseUser,
        forceRefresh: true,
      );
      if (refreshed == null) {
        throw const AuthFailure('Usuário criado, mas sessão indisponível.');
      }
      return refreshed;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<AuthUser> signInWithGoogle() async {
    if (!PlatformInfo.supportsNativeGoogleSignIn) {
      throw const AuthFailure(
        'Login com Google não está disponível nesta plataforma desktop. Utilize e-mail e senha.',
        code: 'unsupported-platform',
      );
    }

    try {
      if (kIsWeb) {
        final credential = await _auth.signInWithPopup(GoogleAuthProvider());
        final user = await mapUserWithClaims(credential.user);
        if (user == null) {
          throw const AuthFailure('Login com Google não retornou usuário.');
        }
        return user;
      }

      final googleAccount = await _google.signIn();
      if (googleAccount == null) {
        throw const AuthFailure(
          'Login com Google cancelado pelo usuário.',
          code: 'cancelled',
        );
      }

      final googleAuth = await googleAccount.authentication;
      final oauthCredential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCredential = await _auth.signInWithCredential(oauthCredential);
      final user = await mapUserWithClaims(userCredential.user);
      if (user == null) {
        throw const AuthFailure('Falha ao autenticar conta Google.');
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    } catch (e) {
      if (e is AuthFailure) rethrow;
      throw AuthFailure('Não foi possível concluir o login com Google: $e');
    }
  }

  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<void> updateDisplayName(String displayName) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Nenhum usuário autenticado.');
    }
    try {
      await user.updateDisplayName(displayName.trim());
      await user.reload();
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<void> reauthenticateWithPassword(String currentPassword) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AuthFailure('Sessão inválida para reautenticação.');
    }
    try {
      final credential = EmailAuthProvider.credential(
        email: email,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Nenhum usuário autenticado.');
    }
    try {
      await reauthenticateWithPassword(currentPassword);
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<void> deleteCurrentAuthUser() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Nenhum usuário autenticado.');
    }
    try {
      await user.delete();
      if (!kIsWeb && PlatformInfo.supportsNativeGoogleSignIn) {
        try {
          await _google.signOut();
        } catch (_) {
          // Ignora erro caso não tenha sessão Google ativa.
        }
      }
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  Future<void> signOut() async {
    _claimsCache.clear();
    await _auth.signOut();
    if (!kIsWeb && PlatformInfo.supportsNativeGoogleSignIn) {
      try {
        await _google.signOut();
      } catch (_) {
        // Ignora erro caso o usuário não tenha entrado com Google.
      }
    }
  }

  AuthUser? _mapUser(
    User? user, {
    bool isApproved = false,
    bool isAdmin = false,
  }) {
    if (user == null) return null;
    final email = user.email ?? '';
    final fallbackName =
        email.contains('@') ? email.split('@').first : 'Usuário';
    return AuthUser(
      uid: user.uid,
      email: email,
      displayName: (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : fallbackName,
      photoUrl: user.photoURL,
      emailVerified: user.emailVerified,
      isApproved: isApproved,
      isAdmin: isAdmin,
      providerIds: user.providerData
          .map((info) => info.providerId)
          .toList(growable: false),
    );
  }

  AuthFailure _mapAuthException(FirebaseAuthException error) {
    final rawMessage = error.message?.trim() ?? '';
    if (rawMessage.contains('pré-aprovado')) {
      return const AuthFailure(
        'Este e-mail não está pré-aprovado para cadastro. Solicite autorização ao administrador.',
        code: 'pre-approval-required',
      );
    }
    if (rawMessage.contains('desativado pelo administrador') ||
        rawMessage.contains('não está autorizado')) {
      return const AuthFailure(
        'Este e-mail não está autorizado ou teve o acesso desativado pelo administrador.',
        code: 'access-denied',
      );
    }

    final message = switch (error.code) {
      'invalid-email' => 'O endereço de e-mail informado não é válido.',
      'user-disabled' => 'Esta conta foi desativada. Entre em contato com o suporte.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' =>
        'E-mail ou senha incorretos.',
      'email-already-in-use' =>
        'Já existe uma conta cadastrada com este e-mail.',
      'weak-password' =>
        'A senha é muito fraca. Utilize pelo menos 6 caracteres.',
      'operation-not-allowed' =>
        'Este método de login ainda não está habilitado no Firebase Console.',
      'admin-restricted-operation' =>
        'Novos cadastros estão restritos pelo administrador.',
      'internal-error' => rawMessage.contains('Cloud Function') ||
              rawMessage.contains('BLOCKING_FUNCTION') ||
              rawMessage.contains('HTTP Error')
          ? 'Acesso recusado pelo controle de pré-aprovação. Verifique se este e-mail está autorizado.'
          : (rawMessage.isNotEmpty
              ? rawMessage
              : 'Erro interno na validação de acesso.'),
      'too-many-requests' =>
        'Muitas tentativas seguidas. Aguarde alguns instantes e tente novamente.',
      'network-request-failed' =>
        'Falha de conexão com a internet. Verifique sua rede.',
      'requires-recent-login' =>
        'Por segurança, confirme sua senha atual antes de concluir esta ação.',
      'popup-closed-by-user' =>
        'Janela de autenticação fechada antes de concluir o login.',
      _ => rawMessage.isNotEmpty
          ? rawMessage
          : 'Erro de autenticação (${error.code}).',
    };
    return AuthFailure(message, code: error.code);
  }
}
