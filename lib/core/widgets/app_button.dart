import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

enum AppButtonVariant { primary, tonal, text, outlined }

/// Bouton générique Ngenou (variantes primaire, tonal, texte, contour).
///
/// `color` permet de teinter le bouton avec une couleur sémantique du thème
/// (`context.colors.success`, `context.colors.error`…) sans coder de couleur
/// en dur dans les pages.
class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final bool pill;
  final bool fullWidth;
  final Color? color;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.pill = false,
    this.fullWidth = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = color ?? c.primary;
    final shape = pill
        ? const StadiumBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          );

    final progressColor = variant == AppButtonVariant.primary
        ? Colors.white
        : accent;

    final child = Row(
      mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: progressColor,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ] else if (icon != null) ...[
          Icon(icon, size: 17),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelLarge?.copyWith(
              color: variant == AppButtonVariant.primary
                  ? Colors.white
                  : accent,
            ),
          ),
        ),
      ],
    );

    final btn = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: accent.withValues(alpha: 0.4),
          disabledForegroundColor: Colors.white,
          shape: shape,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        child: child,
      ),
      AppButtonVariant.tonal => FilledButton.tonal(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: accent.withValues(alpha: 0.14),
          foregroundColor: accent,
          shape: shape,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        child: child,
      ),
      AppButtonVariant.text => TextButton(
        onPressed: loading ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: shape,
          minimumSize: const Size(0, 40),
        ),
        child: child,
      ),
      AppButtonVariant.outlined => OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: accent.withValues(alpha: 0.65), width: 1.2),
          shape: shape,
          minimumSize: const Size(0, 44),
        ),
        child: child,
      ),
    };

    if (!fullWidth) return btn;
    return SizedBox(width: double.infinity, child: btn);
  }
}
