import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Carte générique Ngenou avec rayon 20 px, ombre douce en mode clair,
/// bordure fine + léger dégradé en mode sombre, état hover et pression.
class AppCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final Color? highlightColor;

  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.highlightColor,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;

    final borderColor = widget.highlightColor != null
        ? widget.highlightColor!.withValues(alpha: 0.45)
        : (_hovered
              ? c.primary.withValues(alpha: isDark ? 0.35 : 0.28)
              : (isDark ? c.border : Colors.transparent));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: AppDurations.fast,
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: isDark ? null : c.cardSurface,
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.cardSurface, c.cardSurfaceEnd],
                  )
                : null,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: isDark
                ? (_hovered ? AppShadows.cardDarkHover(c.primary) : const [])
                : AppShadows.cardLight(hovered: _hovered),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              mouseCursor: widget.onTap != null
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              onTap: widget.onTap,
              onTapDown: widget.onTap != null
                  ? (_) => setState(() => _pressed = true)
                  : null,
              onTapUp: widget.onTap != null
                  ? (_) => setState(() => _pressed = false)
                  : null,
              onTapCancel: widget.onTap != null
                  ? () => setState(() => _pressed = false)
                  : null,
              child: Padding(
                padding:
                    widget.padding ??
                    const EdgeInsets.all(AppSpacing.cardPadding),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
