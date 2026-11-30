import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../../core/constants/firestore_collections.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/firebase_error_mapper.dart';
import '../../../../core/services/firebase_bootstrap_service.dart';
import '../../domain/entities/allowed_email_entry.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/access_control_repository.dart';
import '../datasources/firebase_auth_datasource.dart';

/// Implementação Firebase para verificação de e-mail e gestão administrativa
/// da lista de e-mails pré-aprovados (`allowed_emails`).
class FirebaseAccessControlRepository implements AccessControlRepository {
  FirebaseAccessControlRepository({
    required FirebaseBootstrapState bootstrapState,
    required FirebaseAuthDatasource authDatasource,
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _bootstrapState = bootstrapState,
        _authDatasource = authDatasource,
        _firestore = firestore,
        _functions = functions;

  final FirebaseBootstrapState _bootstrapState;
  final FirebaseAuthDatasource _authDatasource;
  final FirebaseFirestore? _firestore;
  final FirebaseFunctions? _functions;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseFunctions get _fn =>
      _functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  void _ensureReady() {
    if (!_bootstrapState.isReady) {
      throw const NotConfiguredFailure(
        'Firebase ainda não conectado nesta sessão.',
      );
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    _ensureReady();
    await _authDatasource.sendEmailVerification();
  }

  @override
  Future<AuthUser?> reloadAndRefreshSession() async {
    _ensureReady();
    return _authDatasource.reloadAndRefreshSession();
  }

  @override
  Stream<List<AllowedEmailEntry>> watchAllowedEmails() {
    if (!_bootstrapState.isReady) {
      return Stream<List<AllowedEmailEntry>>.value(const []);
    }
    return _db
        .collection(FirestoreCollections.allowedEmails)
        .orderBy('email')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map((doc) {
            final data = doc.data();
            final createdRaw = data['createdAt'];
            final updatedRaw = data['updatedAt'];
            return AllowedEmailEntry(
              email: (data['email'] as String?) ?? doc.id,
              role: (data['role'] as String?) == 'admin' ? 'admin' : 'user',
              enabled: (data['enabled'] as bool?) ?? false,
              notes: data['notes'] as String?,
              createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
              updatedAt: updatedRaw is Timestamp ? updatedRaw.toDate() : null,
            );
          }).toList(growable: false),
        );
  }

  @override
  Future<void> upsertAllowedEmail({
    required String email,
    required String role,
    required bool enabled,
    String? notes,
  }) async {
    _ensureReady();
    try {
      await _fn.httpsCallable('manageAllowedEmail').call<dynamic>({
        'action': 'upsert',
        'email': email.trim().toLowerCase(),
        'role': role == 'admin' ? 'admin' : 'user',
        'enabled': enabled,
        'notes': notes?.trim(),
      });
    } on FirebaseFunctionsException catch (e) {
      throw AuthFailure(
        e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Não foi possível salvar o e-mail pré-aprovado.',
        code: e.code,
      );
    } on FirebaseException catch (e) {
      throw mapFirebaseFailure(
        e,
        fallbackMessage: 'Não foi possível salvar o e-mail pré-aprovado.',
      );
    }
  }

  @override
  Future<void> deleteAllowedEmail({required String email}) async {
    _ensureReady();
    try {
      await _fn.httpsCallable('manageAllowedEmail').call<dynamic>({
        'action': 'delete',
        'email': email.trim().toLowerCase(),
      });
    } on FirebaseFunctionsException catch (e) {
      throw AuthFailure(
        e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Não foi possível remover o e-mail pré-aprovado.',
        code: e.code,
      );
    } on FirebaseException catch (e) {
      throw mapFirebaseFailure(
        e,
        fallbackMessage: 'Não foi possível remover o e-mail pré-aprovado.',
      );
    }
  }
}
