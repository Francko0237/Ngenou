import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

enum AppButtonVariant { primary, tonal, text }

/// Bouton générique Ngenou (variantes primaire, tonal, texte).
class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final bool pill;
  final bool fullWidth;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.pill = false,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = pill
        ? const StadiumBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          );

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
              color: variant == AppButtonVariant.primary
                  ? c.onPrimary
                  : c.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ] else if (icon != null) ...[
          Icon(icon, size: 17),
          const SizedBox(width: 6),
        ],
        Text(label, style: context.text.labelLarge),
      ],
    );

    final btn = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          shape: shape,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        child: child,
      ),
      AppButtonVariant.tonal => FilledButton.tonal(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: c.primaryContainer,
          foregroundColor: c.primary,
          shape: shape,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        child: child,
      ),
      AppButtonVariant.text => TextButton(
        onPressed: loading ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          shape: shape,
          minimumSize: const Size(0, 40),
        ),
        child: child,
      ),
    };

    if (!fullWidth) return btn;
    return SizedBox(width: double.infinity, child: btn);
  }
}
