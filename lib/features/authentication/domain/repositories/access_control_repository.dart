import '../entities/allowed_email_entry.dart';
import '../entities/auth_user.dart';

/// Contrato para verificação de e-mail e gestão administrativa de pré-aprovações.
abstract interface class AccessControlRepository {
  Future<void> sendEmailVerification();

  Future<AuthUser?> reloadAndRefreshSession();

  Stream<List<AllowedEmailEntry>> watchAllowedEmails();

  Future<void> upsertAllowedEmail({
    required String email,
    required String role,
    required bool enabled,
    String? notes,
  });

  Future<void> deleteAllowedEmail({required String email});
}
