import 'package:flutter/material.dart';

/// Card colapsável reutilizável no padrão Material 3 para manter a tela limpa
/// sem esconder informações importantes ao alcance de um toque.
class CollapsibleSectionCard extends StatefulWidget {
  const CollapsibleSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.accentColor,
    this.trailing,
    this.initiallyExpanded = false,
    this.headerPadding = const EdgeInsets.fromLTRB(14, 11, 12, 11),
    this.bodyPadding = const EdgeInsets.fromLTRB(14, 0, 14, 12),
    this.headerKey,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color? accentColor;
  final Widget? trailing;
  final Widget child;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry headerPadding;
  final EdgeInsetsGeometry bodyPadding;
  final Key? headerKey;

  @override
  State<CollapsibleSectionCard> createState() => _CollapsibleSectionCardState();
}

class _CollapsibleSectionCardState extends State<CollapsibleSectionCard> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final dividerColor = theme.colorScheme.outlineVariant.withOpacity(0.5);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: widget.title,
            hint: _expanded ? 'Recolher seção' : 'Expandir seção',
            child: InkWell(
              key: widget.headerKey,
              onTap: _toggle,
              child: Padding(
                padding: widget.headerPadding,
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(widget.icon, size: 17, color: accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (widget.subtitle != null &&
                              widget.subtitle!.trim().isNotEmpty)
                            Text(
                              widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 8),
                      widget.trailing!,
                    ],
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Padding(
                      padding: widget.bodyPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: dividerColor,
                          ),
                          const SizedBox(height: 10),
                          widget.child,
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seção colapsável padrão para exibir botões de lançamento rápido em tamanho normal
/// sem ocupar espaço vertical constante na tela.
class CollapsibleQuickActionsCard extends StatelessWidget {
  const CollapsibleQuickActionsCard({
    super.key,
    required this.actions,
    this.title = 'Ações rápidas',
    this.subtitle = 'Receita, despesa, cartão e mais',
    this.icon = Icons.bolt_rounded,
    this.accentColor,
    this.initiallyExpanded = false,
  });

  final List<Widget> actions;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color? accentColor;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return CollapsibleSectionCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      accentColor: accentColor,
      initiallyExpanded: initiallyExpanded,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: actions,
      ),
    );
  }
}
