import 'package:material_ui/material_ui.dart';
import '../../../core/theme/ngenou_theme_ext.dart';

/// Conteneur de carte de publication réutilisable :
/// rayon 20 px, ombre diffuse en mode clair, bordure fine + léger dégradé en mode sombre,
/// état hover sur desktop et micro-animation de pression (scale 0.985).
class PostCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const PostCard({
    super.key,
    required this.child,
    this.onTap,
  });

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;

    final borderColor = _hovered
        ? scheme.primary.withValues(alpha: isDark ? 0.35 : 0.28)
        : (isDark ? tokens.cardBorder : Colors.transparent);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: isDark ? null : tokens.cardSurface,
            gradient: isDark
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tokens.cardSurface, tokens.cardSurfaceEnd],
                  )
                : null,
            borderRadius: BorderRadius.circular(tokens.cardRadius),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: isDark
                ? (_hovered
                      ? [
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: 0.08),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : const [])
                : [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _hovered ? 0.085 : 0.05,
                      ),
                      blurRadius: _hovered ? 22 : 16,
                      offset: Offset(0, _hovered ? 8 : 5),
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.cardRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(tokens.cardRadius),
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
                padding: EdgeInsets.all(tokens.cardPadding),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
