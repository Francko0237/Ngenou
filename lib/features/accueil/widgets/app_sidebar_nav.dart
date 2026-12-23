import 'package:material_ui/material_ui.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/theme/ngenou_theme_ext.dart';
import '../../../core/widgets/user_avatar.dart';
import 'app_bottom_nav.dart';

/// Barre latérale de navigation pour desktop (>= 1024 px).
/// - Peut être réduite (rail compact 76 px avec infobulles) ou étendue (250 px)
///   en cliquant sur le bouton de bascule ou en recliquant sur l'onglet actif.
class AppSidebarNav extends StatelessWidget {
  final bool compact;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<AppBottomNavItem> items;
  final String username;
  final String? avatarUrl;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback? onToggleCompact;

  const AppSidebarNav({
    super.key,
    required this.compact,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.items,
    required this.username,
    this.avatarUrl,
    required this.onOpenProfile,
    required this.onOpenSettings,
    this.onToggleCompact,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
        child: ClipRect(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showCompact = compact || constraints.maxWidth < 170;

              return Column(
                children: [
                  // ── Logo + Nom + bouton réduire/agrandir ───────────────────
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      showCompact ? 0 : 18,
                      16,
                      showCompact ? 0 : 10,
                      showCompact ? 8 : 16,
                    ),
                    child: showCompact
                        ? Column(
                            children: [
                              Tooltip(
                                message: context.t('nav.expand_sidebar'),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  mouseCursor: SystemMouseCursors.click,
                                  onTap: onToggleCompact,
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Image.asset(
                                      'assets/images/logo.png',
                                      height: 36,
                                      width: 36,
                                    ),
                                  ),
                                ),
                              ),
                              if (onToggleCompact != null) ...[
                                const SizedBox(height: 6),
                                Tooltip(
                                  message: context.t('nav.expand_sidebar'),
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    onPressed: onToggleCompact,
                                    icon: Icon(
                                      Icons.chevron_right_rounded,
                                      size: 20,
                                      color: tokens.mutedText,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : Row(
                            children: [
                              Image.asset(
                                'assets/images/logo.png',
                                height: 36,
                                width: 36,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Ngenou',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                    fontSize: 20,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (onToggleCompact != null)
                                Tooltip(
                                  message: context.t('nav.collapse_sidebar'),
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 34,
                                      minHeight: 34,
                                    ),
                                    padding: EdgeInsets.zero,
                                    onPressed: onToggleCompact,
                                    icon: Icon(
                                      Icons.chevron_left_rounded,
                                      size: 20,
                                      color: tokens.mutedText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),

                  // ── Destinations verticales ────────────────────────────────
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: showCompact ? 10 : 14,
                      ),
                      children: [
                        ...List.generate(items.length, (idx) {
                          final item = items[idx];
                          final selected = idx == selectedIndex;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _SidebarNavRow(
                              compact: showCompact,
                              item: item,
                              selected: selected,
                              isDark: isDark,
                              onTap: () => onDestinationSelected(idx),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  // ── Pied : Profil + Réglages ───────────────────────────────
                  Divider(height: 1, color: tokens.cardBorder),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: showCompact ? 10 : 14,
                      vertical: 12,
                    ),
                    child: showCompact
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
                                message: context.t('nav.settings'),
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
                                tooltip: context.t('nav.account_settings'),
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
              );
            },
          ),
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
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    widget.selected ? widget.item.activeIcon : widget.item.icon,
                    size: 21,
                    color: widget.selected ? scheme.primary : tokens.mutedText,
                  ),
                  if (widget.compact && widget.item.badgeCount > 0)
                    Positioned(
                      right: -7,
                      top: -5,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.error,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.item.badgeCount > 99
                              ? '99+'
                              : '${widget.item.badgeCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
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
                if (widget.item.badgeCount > 0)
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.item.badgeCount > 99
                          ? '99+'
                          : '${widget.item.badgeCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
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
