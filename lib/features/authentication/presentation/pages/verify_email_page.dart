import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../application/controllers/auth_controller.dart';
import '../../application/providers/auth_providers.dart';
import '../widgets/auth_scaffold.dart';

/// Tela de bloqueio pós-login/cadastro para confirmar propriedade do e-mail
/// (obrigatório em contas E-mail/Senha) ou atualizar claims de pré-aprovação.
class VerifyEmailPage extends ConsumerWidget {
  const VerifyEmailPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionUser = ref.watch(authSessionUserProvider);
    final authState = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final needsEmailVerification = !(sessionUser?.emailVerified ?? false);

    return AuthScaffold(
      title: needsEmailVerification
          ? 'Confirme seu e-mail'
          : 'Atualizar autorização',
      subtitle: needsEmailVerification
          ? 'Para proteger contas pré-aprovadas com senha, confirme o link enviado para o seu e-mail antes de acessar o sistema.'
          : 'Sua conta precisa atualizar o token de acesso pré-aprovado.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sessionUser != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceVariant.withOpacity(0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.mark_email_unread_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sessionUser.email,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          needsEmailVerification
                              ? 'Verificação de e-mail pendente'
                              : 'Aguardando atualização de permissão',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (authState.errorMessage != null) ...[
            AuthFeedbackBanner(
              message: authState.errorMessage!,
              color: AppColors.expense,
              icon: Icons.error_outline_rounded,
            ),
            const SizedBox(height: 14),
          ],
          if (authState.infoMessage != null) ...[
            AuthFeedbackBanner(
              message: authState.infoMessage!,
              color: AppColors.income,
              icon: Icons.check_circle_outline_rounded,
            ),
            const SizedBox(height: 14),
          ],
          FilledButton.icon(
            onPressed: authState.isLoading
                ? null
                : () async {
                    final ok = await ref
                        .read(authControllerProvider.notifier)
                        .refreshVerificationAndAccess();
                    if (ok && context.mounted) {
                      context.go(AppRoutes.dashboard);
                    }
                  },
            icon: authState.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_user_outlined),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                needsEmailVerification
                    ? 'Já verifiquei — Entrar'
                    : 'Atualizar permissão de acesso',
              ),
            ),
          ),
          if (needsEmailVerification) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: authState.isLoading
                  ? null
                  : () => ref
                      .read(authControllerProvider.notifier)
                      .sendEmailVerification(),
              icon: const Icon(Icons.send_outlined),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('Reenviar e-mail de verificação'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: authState.isLoading
                ? null
                : () async {
                    await ref.read(authControllerProvider.notifier).signOut();
                    if (context.mounted) {
                      context.go(AppRoutes.login);
                    }
                  },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sair e entrar com outra conta'),
          ),
        ],
      ),
    );
  }
}
