import 'package:material_ui/material_ui.dart';
import '../theme/ngenou_theme_ext.dart';

/// Feuille modale réutilisable respectant la surface du thème :
/// - Sur mobile (< 1024 px) : feuille qui monte du bas avec poignée discrète
/// - Sur desktop (>= 1024 px) : boîte de dialogue centrée (max 560 px, coins 24 px)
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
    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 1024;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final inner = Column(
      mainAxisSize: heightFactor == null ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (!isDesktop) ...[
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
        ] else
          const SizedBox(height: 6),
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

    final borderRadius = isDesktop
        ? BorderRadius.circular(24)
        : const BorderRadius.vertical(top: Radius.circular(24));

    return SafeArea(
      top: isDesktop,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isDesktop ? 560 : 680),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.cardSurface,
              borderRadius: borderRadius,
              border: isDark
                  ? Border.all(color: tokens.cardBorder)
                  : (isDesktop
                        ? Border.all(color: tokens.cardBorder)
                        : null),
              boxShadow: isDesktop
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.45 : 0.14,
                        ),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ]
                  : null,
            ),
            padding: EdgeInsets.only(bottom: isDesktop ? 0 : bottomInset),
            child: heightFactor != null
                ? SizedBox(
                    height:
                        MediaQuery.of(context).size.height *
                        (isDesktop ? 0.76 : heightFactor!),
                    child: inner,
                  )
                : inner,
          ),
        ),
      ),
    );
  }
}

/// Ouvre un [AppBottomSheet] en feuille du bas sur mobile (< 1024 px)
/// ou en boîte de dialogue centrée sur desktop (>= 1024 px).
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
  final barrier = Colors.black.withValues(alpha: isDark ? 0.50 : 0.32);

  if (isDesktop) {
    return showDialog<T>(
      context: context,
      barrierColor: barrier,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: builder(ctx),
      ),
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: barrier,
    builder: builder,
  );
}
