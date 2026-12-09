import 'package:material_ui/material_ui.dart';
import '../../../core/theme/ngenou_theme_ext.dart';

/// Conteneur de carte de publication réutilisable :
/// rayon 20 px, ombre diffuse en mode clair, bordure fine + léger dégradé en mode sombre,
/// et micro-animation de pression (scale 0.985).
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.ngenouTokens;

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Container(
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
          border: isDark
              ? Border.all(color: tokens.cardBorder, width: 1)
              : null,
          boxShadow: isDark
              ? const []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.055),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(tokens.cardRadius),
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: Padding(
              padding: EdgeInsets.all(tokens.cardPadding),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
