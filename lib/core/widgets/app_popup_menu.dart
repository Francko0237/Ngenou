import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Élément de menu contextuel (`PopupMenuButton`) moderne et cohérent avec Ngenou.
///
/// Affiche une pastille d'icône teintée à gauche et un libellé net.
PopupMenuItem<T> appPopupMenuItem<T>({
  required BuildContext context,
  required T value,
  required IconData icon,
  required String label,
  bool destructive = false,
  Color? color,
}) {
  final c = context.colors;
  final fg = destructive ? c.error : (color ?? c.textPrimary);

  return PopupMenuItem<T>(
    value: value,
    height: 44,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: fg.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: fg),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: fg,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Séparateur discret entre groupes d'actions dans un menu contextuel.
PopupMenuEntry<T> appPopupDivider<T>(BuildContext context) {
  return const PopupMenuDivider(height: 8);
}
