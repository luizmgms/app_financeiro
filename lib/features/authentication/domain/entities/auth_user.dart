import 'package:equatable/equatable.dart';

/// Usuário autenticado na sessão atual.
class AuthUser extends Equatable {
  const AuthUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.emailVerified = false,
    this.isApproved = true,
    this.isAdmin = false,
    this.providerIds = const [],
  });

  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
  final bool emailVerified;
  final bool isApproved;
  final bool isAdmin;
  final List<String> providerIds;

  bool get hasPasswordProvider => providerIds.contains('password');
  bool get hasGoogleProvider => providerIds.contains('google.com');
  bool get canAccessWorkspace => emailVerified && isApproved;

  @override
  List<Object?> get props => [
        uid,
        email,
        displayName,
        photoUrl,
        emailVerified,
        isApproved,
        isAdmin,
        providerIds,
      ];
}
