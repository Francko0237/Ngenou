import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';
import '../theme/ngenou_theme_ext.dart';

/// Barre d'onglets en pilules / segmented control épurée avec transition animée
/// et badges rouges optionnels (style WhatsApp / messagerie moderne).
class AppTabBar extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool scrollable;
  final List<int>? badgeCounts;

  const AppTabBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.scrollable = true,
    this.badgeCounts,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final c = context.colors;

    final items = List.generate(labels.length, (idx) {
      final selected = idx == selectedIndex;
      final badge =
          (badgeCounts != null && idx < badgeCounts!.length)
              ? badgeCounts![idx]
              : 0;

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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      labels[idx],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? scheme.onPrimary : tokens.mutedText,
                      ),
                    ),
                  ),
                  if (badge > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.error,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ],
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
