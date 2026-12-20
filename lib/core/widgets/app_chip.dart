import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

enum AppSemanticTone { primary, success, warning, error, info, question, neutral }

/// Badge sémantique doux avec fond translucide.
class AppBadge extends StatelessWidget {
  final String label;
  final IconData? icon;
  final AppSemanticTone tone;

  const AppBadge({
    super.key,
    required this.label,
    this.icon,
    this.tone = AppSemanticTone.primary,
  });

  Color _toneColor(AppColorTokens c) => switch (tone) {
    AppSemanticTone.primary => c.primary,
    AppSemanticTone.success => c.success,
    AppSemanticTone.warning => c.warning,
    AppSemanticTone.error => c.error,
    AppSemanticTone.info => c.info,
    AppSemanticTone.question => c.questionBadge,
    AppSemanticTone.neutral => c.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(context.colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip sélectionnable cohérent avec [AppTabBar].
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showCheck;

  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showCheck = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: selected ? c.primary : c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected && showCheck) ...[
                Icon(Icons.check_rounded, size: 15, color: c.primary),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: context.text.bodyMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.primary : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
