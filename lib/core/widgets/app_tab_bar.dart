import 'package:material_ui/material_ui.dart';
import '../theme/ngenou_theme_ext.dart';

/// Barre d'onglets en pilules / segmented control épurée avec transition animée.
class AppTabBar extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool scrollable;

  const AppTabBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;

    final items = List.generate(labels.length, (idx) {
      final selected = idx == selectedIndex;

      return Padding(
        padding: EdgeInsets.only(right: idx == labels.length - 1 ? 0 : 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(tokens.chipRadius),
            mouseCursor: SystemMouseCursors.click,
            hoverColor: scheme.primary.withValues(alpha: 0.08),
            onTap: () => onChanged(idx),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? scheme.primary : tokens.subtleSurface,
                borderRadius: BorderRadius.circular(tokens.chipRadius),
                border: Border.all(
                  color: selected ? scheme.primary : tokens.cardBorder,
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  labels[idx],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.onPrimary : tokens.mutedText,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });

    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(children: items),
      );
    }

    return Row(
      children: items.map((w) => Expanded(child: w)).toList(),
    );
  }
}
