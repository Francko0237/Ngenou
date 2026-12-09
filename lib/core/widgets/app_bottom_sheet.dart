import 'package:material_ui/material_ui.dart';
import '../theme/ngenou_theme_ext.dart';

/// Feuille modale réutilisable respectant la surface du thème (bleu nuit en sombre,
/// blanc en clair), coins supérieurs 24 px, poignée discrète et clavier SafeArea.
class AppBottomSheet extends StatelessWidget {
  final String title;
  final VoidCallback? onClose;
  final Widget child;
  final double? heightFactor;

  const AppBottomSheet({
    super.key,
    required this.title,
    this.onClose,
    required this.child,
    this.heightFactor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.ngenouTokens;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final inner = Column(
      mainAxisSize: heightFactor == null ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.close_rounded, color: tokens.mutedText),
                onPressed: onClose ?? () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: tokens.cardBorder),
        if (heightFactor != null) Expanded(child: child) else child,
      ],
    );

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.cardSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: isDark
                  ? Border(
                      top: BorderSide(color: tokens.cardBorder),
                      left: BorderSide(color: tokens.cardBorder),
                      right: BorderSide(color: tokens.cardBorder),
                    )
                  : null,
            ),
            padding: EdgeInsets.only(bottom: bottomInset),
            child: heightFactor != null
                ? SizedBox(
                    height: MediaQuery.of(context).size.height * heightFactor!,
                    child: inner,
                  )
                : inner,
          ),
        ),
      ),
    );
  }
}

/// Ouvre un [AppBottomSheet] avec un voile (scrim) léger et respectueux du thème.
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.48 : 0.30),
    builder: builder,
  );
}
