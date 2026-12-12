import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Petit intitulé de section (uppercase lettré) avec barre d'accent discrète.
///
/// Utilisé au-dessus des groupes de cartes (Paramètres, Profil…).
class AppSectionLabel extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const AppSectionLabel(this.label, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        bottom: 10,
        top: 6,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: c.textSecondary.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: context.text.labelSmall?.copyWith(
                letterSpacing: 1.3,
                color: c.textSecondary,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
