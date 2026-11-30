import 'package:equatable/equatable.dart';

/// Entrada na lista administrativa de e-mails pré-aprovados (`allowed_emails`).
class AllowedEmailEntry extends Equatable {
  const AllowedEmailEntry({
    required this.email,
    required this.role,
    required this.enabled,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  final String email;
  final String role;
  final bool enabled;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAdmin => role == 'admin';

  @override
  List<Object?> get props => [
        email,
        role,
        enabled,
        notes,
        createdAt,
        updatedAt,
      ];
}
