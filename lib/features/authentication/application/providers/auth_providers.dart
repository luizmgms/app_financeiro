import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/app_bootstrap_provider.dart';
import '../../data/datasources/firebase_auth_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/firebase_access_control_repository.dart';
import '../../domain/entities/allowed_email_entry.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/access_control_repository.dart';
import '../../domain/repositories/auth_repository.dart';

final firebaseAuthDatasourceProvider = Provider<FirebaseAuthDatasource>((ref) {
  return FirebaseAuthDatasource();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final bootstrap = ref.watch(appBootstrapStateProvider);
  final datasource = ref.watch(firebaseAuthDatasourceProvider);
  return AuthRepositoryImpl(
    bootstrapState: bootstrap.firebase,
    datasource: datasource,
  );
});

final accessControlRepositoryProvider =
    Provider<AccessControlRepository>((ref) {
  final bootstrap = ref.watch(appBootstrapStateProvider);
  final datasource = ref.watch(firebaseAuthDatasourceProvider);
  return FirebaseAccessControlRepository(
    bootstrapState: bootstrap.firebase,
    authDatasource: datasource,
  );
});

final authStateChangesProvider = StreamProvider<AuthUser?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.authStateChanges();
});

/// Sessão bruta do Firebase Auth (inclui usuários aguardando verificação de e-mail).
final authSessionUserProvider = Provider<AuthUser?>((ref) {
  final authState = ref.watch(authStateChangesProvider);
  return authState.valueOrNull;
});

/// Usuário autenticado e liberado para ler/gravar dados no workspace.
final currentAuthUserProvider = Provider<AuthUser?>((ref) {
  final user = ref.watch(authSessionUserProvider);
  if (user == null || !user.canAccessWorkspace) {
    return null;
  }
  return user;
});

/// Lista em tempo real de e-mails pré-aprovados (somente para administradores).
final allowedEmailsStreamProvider =
    StreamProvider<List<AllowedEmailEntry>>((ref) {
  final bootstrap = ref.watch(appBootstrapStateProvider);
  final authUser = ref.watch(currentAuthUserProvider);
  if (!bootstrap.firebase.isReady || authUser == null || !authUser.isAdmin) {
    return Stream<List<AllowedEmailEntry>>.value(const []);
  }
  return ref.watch(accessControlRepositoryProvider).watchAllowedEmails();
});
