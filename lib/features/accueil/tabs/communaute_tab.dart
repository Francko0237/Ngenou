import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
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
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.feedMaxWidth,
        ),
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: AppSectionHeader(
                title: 'Communauté',
                subtitle: 'Groupes, camarades et ton jardin de savoir',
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
                  labels: const ['Groupes', 'Amis', 'Mon Jardin'],
                  selectedIndex: _section,
                  scrollable: true,
                  onChanged: (idx) => setState(() => _section = idx),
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
    final showSidePanel = context.isLargeDesktop;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Colonne principale (Groupes / Amis / Mon Jardin) ──────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: AppSectionHeader(
                            title: 'Communauté',
                            subtitle:
                                'Groupes, camarades et ton jardin de savoir',
                          ),
                        ),
                        if (!showSidePanel) ...[
                          const SizedBox(width: AppSpacing.md),
                          SizedBox(
                            key: widget.segmentedKey,
                            child: AppTabBar(
                              labels: const ['Groupes', 'Amis', 'Mon Jardin'],
                              selectedIndex: _section,
                              scrollable: true,
                              onChanged: (idx) =>
                                  setState(() => _section = idx),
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

              // ── Panneau latéral droit (Desktop large >= 1280 px) ──────────
              if (showSidePanel) ...[
                const SizedBox(width: AppSpacing.lg),
                SizedBox(
                  width: 310,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppCard(
                          key: widget.segmentedKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Espaces Communauté',
                                style: context.text.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              _DesktopSectionTile(
                                icon: Icons.groups_rounded,
                                title: 'Groupes',
                                subtitle: 'Salons, entraide et projets',
                                selected: _section == 0,
                                onTap: () => setState(() => _section = 0),
                              ),
                              const SizedBox(height: AppSpacing.xs + 2),
                              _DesktopSectionTile(
                                icon: Icons.people_alt_rounded,
                                title: 'Amis & Messages',
                                subtitle: 'Discussions directes et camarades',
                                selected: _section == 1,
                                onTap: () => setState(() => _section = 1),
                              ),
                              const SizedBox(height: AppSpacing.xs + 2),
                              _DesktopSectionTile(
                                icon: Icons.local_florist_rounded,
                                title: 'Mon Jardin',
                                subtitle: 'Notes, favoris et espace personnel',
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
                                      'Créer un groupe',
                                      style: context.text.titleSmall,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'Lance un groupe d\'étude ou un salon d\'entraide avec tes camarades.',
                                style: context.text.bodySmall,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AppButton(
                                label: 'Nouveau groupe',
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
          ),
        ),
      ),
    );
  }
}

class _DesktopSectionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _DesktopSectionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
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
            ],
          ),
        ),
      ),
    );
  }
}
