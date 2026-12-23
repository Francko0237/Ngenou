import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/app_flow_service.dart';
import '../../../core/services/social_unread_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_section_header.dart';
import '../../../core/widgets/app_tab_bar.dart';
import '../../social/friends_page.dart';
import '../../social/groups_page.dart';
import '../../social/personal_space_page.dart';
import '../../social/widgets/group_form_dialog.dart';

class CommunauteTab extends StatefulWidget {
  final GlobalKey? segmentedKey;
  const CommunauteTab({super.key, this.segmentedKey});

  @override
  State<CommunauteTab> createState() => _CommunauteTabState();
}

class _CommunauteTabState extends State<CommunauteTab> {
  int _section = 0; // 0 = Groupes, 1 = Amis, 2 = Mon Jardin

  @override
  Widget build(BuildContext context) {
    if (!context.isDesktop) {
      return _buildMobileLayout(context);
    }
    return _buildDesktopLayout(context);
  }

  Widget _buildMobileLayout(BuildContext context) {
    final unread = context.watch<SocialUnreadService>();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.feedMaxWidth,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: AppSectionHeader(
                title: context.t('community.title'),
                subtitle: context.t('community.subtitle'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: SizedBox(
                key: widget.segmentedKey,
                width: double.infinity,
                child: AppTabBar(
                  labels: [
                    context.t('community.groups'),
                    context.t('community.friends'),
                    context.t('community.my_garden'),
                  ],
                  badgeCounts: [
                    unread.totalGroupsBadge,
                    unread.totalFriendsBadge,
                    0,
                  ],
                  selectedIndex: _section,
                  scrollable: false,
                  onChanged: (idx) {
                    setState(() => _section = idx);
                    if (idx == 0 || idx == 1) {
                      AppFlowService.notifySocialDataChanged();
                    }
                  },
                ),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _section,
                children: const [
                  GroupsPage(embedded: true),
                  FriendsPage(embedded: true),
                  PersonalSpacePage(embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    final c = context.colors;
    final unread = context.watch<SocialUnreadService>();
    final showSidePanel = context.isLargeDesktop;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Colonne principale centrée (Groupes / Amis / Mon Jardin) ──────────
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AppSectionHeader(
                            title: context.t('community.title'),
                            subtitle: context.t('community.subtitle'),
                          ),
                        ),
                        if (!showSidePanel) ...[
                          const SizedBox(width: AppSpacing.md),
                          SizedBox(
                            key: widget.segmentedKey,
                            child: AppTabBar(
                              labels: [
                                context.t('community.groups'),
                                context.t('community.friends'),
                                context.t('community.my_garden'),
                              ],
                              badgeCounts: [
                                unread.totalGroupsBadge,
                                unread.totalFriendsBadge,
                                0,
                              ],
                              selectedIndex: _section,
                              scrollable: true,
                              onChanged: (idx) {
                                setState(() => _section = idx);
                                if (idx == 0 || idx == 1) {
                                  AppFlowService.notifySocialDataChanged();
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.cardSurface.withValues(alpha: 0.45),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(AppRadius.card),
                          ),
                          border: Border(
                            top: BorderSide(color: c.border),
                            left: BorderSide(color: c.border),
                            right: BorderSide(color: c.border),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: IndexedStack(
                          index: _section,
                          children: const [
                            GroupsPage(embedded: true),
                            FriendsPage(embedded: true),
                            PersonalSpacePage(embedded: true),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit collé à droite (Desktop large >= 1280 px) ───
        if (showSidePanel) ...[
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                0,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    key: widget.segmentedKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('community.spaces'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _DesktopSectionTile(
                          icon: Icons.groups_rounded,
                          title: context.t('community.groups'),
                          subtitle: context.t('community.groups_sub'),
                          selected: _section == 0,
                          badgeCount: unread.totalGroupsBadge,
                          onTap: () {
                            setState(() => _section = 0);
                            AppFlowService.notifySocialDataChanged();
                          },
                        ),
                        const SizedBox(height: AppSpacing.xs + 2),
                        _DesktopSectionTile(
                          icon: Icons.people_alt_rounded,
                          title: context.t('community.friends_messages'),
                          subtitle: context.t('community.friends_messages_sub'),
                          selected: _section == 1,
                          badgeCount: unread.totalFriendsBadge,
                          onTap: () {
                            setState(() => _section = 1);
                            AppFlowService.notifySocialDataChanged();
                          },
                        ),
                        const SizedBox(height: AppSpacing.xs + 2),
                        _DesktopSectionTile(
                          icon: Icons.local_florist_rounded,
                          title: context.t('community.my_garden'),
                          subtitle: context.t('community.my_garden_sub'),
                          selected: _section == 2,
                          onTap: () => setState(() => _section = 2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: c.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.chip,
                                ),
                              ),
                              child: Icon(
                                Icons.group_add_rounded,
                                color: c.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                context.t('community.create_group'),
                                style: context.text.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          context.t('community.create_group_desc'),
                          style: context.text.bodySmall,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton(
                          label: context.t('community.new_group'),
                          icon: Icons.add_rounded,
                          fullWidth: true,
                          onPressed: () => GroupFormDialog.show(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DesktopSectionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _DesktopSectionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.button),
        mouseCursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected
                  ? c.primary.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 24,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: selected ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Icon(
                icon,
                size: 20,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 13.5,
                        color: selected ? c.primary : c.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.error,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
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
  }
}
