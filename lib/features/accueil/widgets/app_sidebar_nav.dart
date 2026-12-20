import 'package:material_ui/material_ui.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/theme/ngenou_theme_ext.dart';
import '../../../core/widgets/user_avatar.dart';
import 'app_bottom_nav.dart';

/// Barre latérale de navigation pour desktop (>= 1024 px).
/// - Entre 1024 et 1279 px : rail compact (76 px) avec infobulles (Tooltip)
/// - À partir de 1280 px : barre complète (250 px) avec libellés, bouton Publier et profil.
class AppSidebarNav extends StatelessWidget {
  final bool compact;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<AppBottomNavItem> items;
  final String username;
  final String? avatarUrl;
  final VoidCallback onPublish;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenSettings;
  final GlobalKey? publishKey;

  const AppSidebarNav({
    super.key,
    required this.compact,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.items,
    required this.username,
    this.avatarUrl,
    required this.onPublish,
    required this.onOpenProfile,
    required this.onOpenSettings,
    this.publishKey,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final width = compact ? 76.0 : 250.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: width,
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        border: Border(right: BorderSide(color: tokens.cardBorder, width: 1)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            // ── Logo + Nom en haut ───────────────────────────────────────────
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 0 : 18,
                18,
                compact ? 0 : 16,
                18,
              ),
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Image.asset('assets/images/logo.png', height: 38, width: 38),
                  if (!compact) ...[
                    const SizedBox(width: 10),
                    const Text(
                      'Ngenou',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        fontSize: 20,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // ── Destinations verticales ──────────────────────────────────────
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
                children: [
                  ...List.generate(items.length, (idx) {
                    final item = items[idx];
                    final selected = idx == selectedIndex;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _SidebarNavRow(
                        compact: compact,
                        item: item,
                        selected: selected,
                        isDark: isDark,
                        onTap: () => onDestinationSelected(idx),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  // ── Bouton Publier bien visible ────────────────────────────
                  if (compact)
                    Tooltip(
                      message: context.t('nav.publish_shortcut'),
                      child: Center(
                        child: IconButton.filled(
                          key: publishKey,
                          onPressed: onPublish,
                          style: IconButton.styleFrom(
                            backgroundColor: scheme.primary,
                            foregroundColor: scheme.onPrimary,
                            minimumSize: const Size(46, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 20),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: FilledButton.icon(
                        key: publishKey,
                        onPressed: onPublish,
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: Text(
                          context.t('nav.publish'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ── Pied : Profil + Réglages ─────────────────────────────────────
            Divider(height: 1, color: tokens.cardBorder),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 14,
                vertical: 12,
              ),
              child: compact
                  ? Column(
                      children: [
                        Tooltip(
                          message: username,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            mouseCursor: SystemMouseCursors.click,
                            onTap: onOpenProfile,
                            child: UserAvatar(
                              name: username,
                              avatarUrl: avatarUrl,
                              radius: 18,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Tooltip(
                          message: 'Paramètres',
                          child: IconButton(
                            onPressed: onOpenSettings,
                            icon: Icon(
                              Icons.settings_rounded,
                              size: 20,
                              color: tokens.mutedText,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            mouseCursor: SystemMouseCursors.click,
                            onTap: onOpenProfile,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  UserAvatar(
                                    name: username,
                                    avatarUrl: avatarUrl,
                                    radius: 17,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      username,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Paramètres du compte',
                          onPressed: onOpenSettings,
                          icon: Icon(
                            Icons.settings_rounded,
                            size: 20,
                            color: tokens.mutedText,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarNavRow extends StatefulWidget {
  final bool compact;
  final AppBottomNavItem item;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _SidebarNavRow({
    required this.compact,
    required this.item,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_SidebarNavRow> createState() => _SidebarNavRowState();
}

class _SidebarNavRowState extends State<_SidebarNavRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final activeBg = scheme.primary.withValues(
      alpha: widget.isDark ? 0.18 : 0.12,
    );
    final hoverBg = scheme.primary.withValues(
      alpha: widget.isDark ? 0.08 : 0.06,
    );

    final row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 0 : 12),
          decoration: BoxDecoration(
            color: widget.selected
                ? activeBg
                : (_hovered ? hoverBg : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: widget.compact
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              if (!widget.compact) ...[
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 3.5,
                  height: widget.selected ? 22 : 0,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Icon(
                widget.selected ? widget.item.activeIcon : widget.item.icon,
                size: 21,
                color: widget.selected ? scheme.primary : tokens.mutedText,
              ),
              if (!widget.compact) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: widget.selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: widget.selected
                          ? scheme.primary
                          : (widget.isDark
                                ? Colors.white.withValues(alpha: 0.85)
                                : const Color(0xFF1E293B)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (widget.compact) {
      return Tooltip(message: widget.item.label, child: row);
    }
    return row;
  }
}
