import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failures.dart';
import '../../../profile/application/providers/profile_providers.dart';
import '../providers/auth_providers.dart';

class AuthActionState extends Equatable {
  const AuthActionState({
    this.isLoading = false,
    this.errorMessage,
    this.infoMessage,
  });

  final bool isLoading;
  final String? errorMessage;
  final String? infoMessage;

  @override
  List<Object?> get props => [isLoading, errorMessage, infoMessage];
}

/// Controller responsável pelas operações de autenticação sem lógica nas telas.
class AuthController extends Notifier<AuthActionState> {
  @override
  AuthActionState build() => const AuthActionState();

  void clearMessages() {
    state = AuthActionState(isLoading: state.isLoading);
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AuthActionState(isLoading: true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final profileRepo = ref.read(profileRepositoryProvider);
      final user = await authRepo.signInWithEmail(
        email: email,
        password: password,
      );
      if (user.canAccessWorkspace) {
        await profileRepo.ensureProfile(user: user);
        state = const AuthActionState();
      } else if (!user.emailVerified) {
        state = const AuthActionState(
          infoMessage:
              'Verifique seu e-mail para liberar o acesso à sua conta.',
        );
      } else {
        state = const AuthActionState(
          infoMessage:
              'Sessão aguardando atualização de autorização do administrador.',
        );
      }
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Não foi possível entrar. Tente novamente.',
      );
      return false;
    }
  }

  Future<bool> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    state = const AuthActionState(isLoading: true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final profileRepo = ref.read(profileRepositoryProvider);
      final user = await authRepo.registerWithEmail(
        name: name,
        email: email,
        password: password,
      );
      if (user.canAccessWorkspace) {
        await profileRepo.ensureProfile(user: user);
        state = const AuthActionState();
      } else {
        if (!user.emailVerified) {
          try {
            await ref
                .read(accessControlRepositoryProvider)
                .sendEmailVerification();
          } catch (_) {
            // Caso o envio automático falhe, o usuário pode reenviar na tela de verificação.
          }
        }
        state = const AuthActionState(
          infoMessage:
              'Cadastro pré-aprovado criado! Enviamos um link de confirmação para o seu e-mail.',
        );
      }
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Não foi possível concluir o cadastro.',
      );
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    state = const AuthActionState(isLoading: true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final profileRepo = ref.read(profileRepositoryProvider);
      final user = await authRepo.signInWithGoogle();
      if (user.canAccessWorkspace) {
        await profileRepo.ensureProfile(user: user);
      }
      state = const AuthActionState();
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Erro ao autenticar com a conta Google.',
      );
      return false;
    }
  }

  Future<bool> sendEmailVerification() async {
    state = const AuthActionState(isLoading: true);
    try {
      await ref.read(accessControlRepositoryProvider).sendEmailVerification();
      state = const AuthActionState(
        infoMessage:
            'Enviamos um novo link de verificação. Confira sua caixa de entrada e spam.',
      );
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Não foi possível enviar o e-mail de verificação.',
      );
      return false;
    }
  }

  Future<bool> refreshVerificationAndAccess() async {
    state = const AuthActionState(isLoading: true);
    try {
      final accessRepo = ref.read(accessControlRepositoryProvider);
      final profileRepo = ref.read(profileRepositoryProvider);
      final refreshed = await accessRepo.reloadAndRefreshSession();
      if (refreshed == null) {
        state = const AuthActionState(
          errorMessage: 'Sessão encerrada. Faça login novamente.',
        );
        return false;
      }
      if (!refreshed.emailVerified) {
        state = const AuthActionState(
          errorMessage:
              'Seu e-mail ainda consta como não verificado. Clique no link enviado para sua caixa de entrada.',
        );
        return false;
      }
      if (!refreshed.isApproved) {
        state = const AuthActionState(
          errorMessage:
              'Acesso ainda não autorizado no token atual. Saia e entre novamente para atualizar sua permissão.',
        );
        return false;
      }

      await profileRepo.ensureProfile(user: refreshed);
      state = const AuthActionState();
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Não foi possível verificar o status da conta agora.',
      );
      return false;
    }
  }

  Future<bool> sendPasswordResetEmail({required String email}) async {
    state = const AuthActionState(isLoading: true);
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetEmail(
            email: email,
          );
      state = const AuthActionState(
        infoMessage:
            'Enviamos um link de redefinição de senha para o seu e-mail.',
      );
      return true;
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
      return false;
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Não foi possível enviar o e-mail de recuperação.',
      );
      return false;
    }
  }

  Future<void> signOut() async {
    state = const AuthActionState(isLoading: true);
    try {
      await ref.read(authRepositoryProvider).signOut();
      state = const AuthActionState();
    } on Failure catch (failure) {
      state = AuthActionState(errorMessage: failure.message);
    } catch (_) {
      state = const AuthActionState(
        errorMessage: 'Erro ao encerrar a sessão.',
      );
    }
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthActionState>(
  AuthController.new,
);
