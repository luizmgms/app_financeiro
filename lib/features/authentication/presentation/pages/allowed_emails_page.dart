import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/firebase_error_mapper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_state_view.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../application/providers/auth_providers.dart';
import '../../domain/entities/allowed_email_entry.dart';

/// Painel administrativo para gerenciar os e-mails pré-aprovados (`allowed_emails`).
class AllowedEmailsPage extends ConsumerStatefulWidget {
  const AllowedEmailsPage({super.key});

  @override
  ConsumerState<AllowedEmailsPage> createState() => _AllowedEmailsPageState();
}

class _AllowedEmailsPageState extends ConsumerState<AllowedEmailsPage> {
  bool _isSubmitting = false;

  Future<void> _showAddOrEditDialog({AllowedEmailEntry? existing}) async {
    final result = await showDialog<_AllowedEmailFormResult>(
      context: context,
      builder: (_) => _AllowedEmailFormDialog(existing: existing),
    );

    if (result != null && mounted) {
      await _runAction(() async {
        await ref.read(accessControlRepositoryProvider).upsertAllowedEmail(
              email: result.email,
              role: result.role,
              enabled: result.enabled,
              notes: result.notes,
            );
      }, successMessage: 'Pré-aprovação salva com sucesso.');
    }
  }

  Future<void> _confirmDelete(AllowedEmailEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover pré-aprovação'),
        content: Text(
          'Deseja remover "${entry.email}" da lista de pré-aprovados? O usuário perderá o acesso imediato ao app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _runAction(() async {
        await ref
            .read(accessControlRepositoryProvider)
            .deleteAllowedEmail(email: entry.email);
      }, successMessage: 'E-mail "${entry.email}" removido.');
    }
  }

  Future<void> _runAction(
    Future<void> Function() operation, {
    required String successMessage,
  }) async {
    setState(() => _isSubmitting = true);
    try {
      await operation();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.expense,
          content: Text(
            formatUnexpectedFailureMessage(
              error,
              fallbackMessage: 'Erro ao atualizar lista de pré-aprovação.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(currentAuthUserProvider);
    final entriesAsync = ref.watch(allowedEmailsStreamProvider);

    if (authUser == null || !authUser.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Acessos Pré-Aprovados')),
        body: const EmptyStateView(
          icon: Icons.lock_outline_rounded,
          title: 'Acesso restrito a administradores',
          description:
              'Somente contas com perfil administrador podem gerenciar e-mails pré-aprovados.',
        ),
      );
    }

    final currentAdminEmail = authUser.email.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Acessos Pré-Aprovados'),
        actions: [
          if (_isSubmitting)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSubmitting ? null : () => _showAddOrEditDialog(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Autorizar e-mail'),
      ),
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => EmptyStateView(
          icon: Icons.cloud_off_rounded,
          title: 'Erro ao carregar pré-aprovados',
          description: err.toString(),
        ),
        data: (entries) {
          if (entries.isEmpty) {
            return EmptyStateView(
              icon: Icons.verified_user_outlined,
              title: 'Nenhum e-mail listado',
              description:
                  'Adicione os e-mails autorizados a cadastrar e acessar o aplicativo.',
              actionLabel: 'Autorizar e-mail',
              onAction: () => _showAddOrEditDialog(),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final isSelf = entry.email.toLowerCase() == currentAdminEmail;

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: entry.enabled
                            ? AppColors.primaryLight.withOpacity(0.15)
                            : AppColors.expense.withOpacity(0.15),
                        child: Icon(
                          entry.isAdmin
                              ? Icons.admin_panel_settings_outlined
                              : Icons.person_outline_rounded,
                          color: entry.enabled
                              ? AppColors.primaryLight
                              : AppColors.expense,
                        ),
                      ),
                      title: Text(
                        entry.email,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: entry.isAdmin ? 'Admin' : 'Usuário',
                                color: entry.isAdmin
                                    ? AppColors.transfer
                                    : AppColors.primaryLight,
                              ),
                              StatusBadge(
                                label: entry.enabled ? 'Ativo' : 'Bloqueado',
                                color: entry.enabled
                                    ? AppColors.income
                                    : AppColors.expense,
                              ),
                              if (isSelf)
                                const StatusBadge(
                                  label: 'Sua conta',
                                  color: AppColors.warning,
                                ),
                            ],
                          ),
                          if (entry.notes != null &&
                              entry.notes!.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(entry.notes!),
                          ],
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Editar',
                            onPressed: _isSubmitting
                                ? null
                                : () => _showAddOrEditDialog(existing: entry),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: isSelf
                                ? 'Não é possível remover o próprio administrador'
                                : 'Remover acesso',
                            onPressed: _isSubmitting || isSelf
                                ? null
                                : () => _confirmDelete(entry),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: isSelf ? null : AppColors.expense,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AllowedEmailFormResult {
  const _AllowedEmailFormResult({
    required this.email,
    required this.role,
    required this.enabled,
    required this.notes,
  });

  final String email;
  final String role;
  final bool enabled;
  final String notes;
}

class _AllowedEmailFormDialog extends StatefulWidget {
  const _AllowedEmailFormDialog({this.existing});

  final AllowedEmailEntry? existing;

  @override
  State<_AllowedEmailFormDialog> createState() =>
      _AllowedEmailFormDialogState();
}

class _AllowedEmailFormDialogState extends State<_AllowedEmailFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  late final TextEditingController _notesCtrl;
  late String _selectedRole;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.existing?.email ?? '');
    _notesCtrl = TextEditingController(text: widget.existing?.notes ?? '');
    _selectedRole = widget.existing?.role ?? 'user';
    _enabled = widget.existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(
        isEditing ? 'Editar pré-aprovação' : 'Pré-aprovar novo e-mail',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailCtrl,
                readOnly: isEditing,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail autorizado',
                  hintText: 'usuario@dominio.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (value) {
                  final email = value?.trim().toLowerCase() ?? '';
                  final regex = RegExp(
                    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                  );
                  if (!regex.hasMatch(email)) {
                    return 'Informe um e-mail válido.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _selectedRole,
                decoration: const InputDecoration(
                  labelText: 'Perfil de acesso',
                  prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'user',
                    child: Text('Usuário padrão'),
                  ),
                  DropdownMenuItem(
                    value: 'admin',
                    child: Text('Administrador'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedRole = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Acesso ativo'),
                value: _enabled,
                onChanged: (value) {
                  setState(() => _enabled = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(
                _AllowedEmailFormResult(
                  email: _emailCtrl.text,
                  role: _selectedRole,
                  enabled: _enabled,
                  notes: _notesCtrl.text,
                ),
              );
            }
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
