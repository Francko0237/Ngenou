import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

Color ngenouBgColor(bool isDark) =>
    isDark ? const Color(0xFF0B1120) : const Color(0xFFF6F7FB);

Color ngenouCardColor(bool isDark) =>
    isDark ? const Color(0xFF131C31) : Colors.white;

Color ngenouBorderColor(bool isDark) => isDark
    ? Colors.white.withValues(alpha: 0.10)
    : const Color(0x0D101B3A);

/// Carte moderne NGENOU (cohérente avec CoursTab, ParametresPage et EditProfilePage).
class NgenouCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? highlightColor;

  const NgenouCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;
    final borderColor = highlightColor != null
        ? highlightColor!.withValues(alpha: 0.35)
        : c.border;

    final box = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: highlightColor != null
            ? highlightColor!.withValues(alpha: isDark ? 0.12 : 0.06)
            : c.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
    return box;
  }
}

/// Style de champ texte moderne NGENOU (identique à EditProfilePage).
InputDecoration ngenouInputDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  IconData? prefixIcon,
  Widget? suffixIcon,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final primary = Theme.of(context).primaryColor;

  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: primary) : null,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: ngenouCardColor(isDark),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: ngenouBorderColor(isDark)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: primary, width: 1.5),
    ),
  );
}

/// Sélecteur d'onglets pilule moderne (cohérent avec CoursTab).
class NgenouPillTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool scrollable;

  const NgenouPillTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.scrollable = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    Widget buildItem(int idx) {
      final selected = idx == selectedIndex;
      return GestureDetector(
        onTap: () => onChanged(idx),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(
            vertical: 9,
            horizontal: scrollable ? 14 : 6,
          ),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? context.colors.elevatedSurface : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : const [],
          ),
          alignment: Alignment.center,
          child: Text(
            labels[idx],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? (isDark ? Colors.white : primary)
                  : (isDark ? Colors.white60 : Colors.black54),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: scrollable
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(labels.length, buildItem),
              ),
            )
          : Row(
              children: List.generate(
                labels.length,
                (idx) => Expanded(child: buildItem(idx)),
              ),
            ),
    );
  }
}
