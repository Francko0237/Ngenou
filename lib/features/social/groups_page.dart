import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/models/social_group.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'group_detail_page.dart';
import 'widgets/group_form_dialog.dart';

class GroupsPage extends StatefulWidget {
  final bool embedded;
  const GroupsPage({super.key, this.embedded = false});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _tabIndex = 0;
  bool _loading = true;
  List<SocialGroup> _groups = [];
  List<GroupInvitationItem> _invitations = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        SocialGroupsService.fetchVisibleGroups(),
        SocialGroupsService.fetchMyInvitations(),
      ]);
      if (mounted) {
        setState(() {
          _groups = results[0] as List<SocialGroup>;
          _invitations = results[1] as List<GroupInvitationItem>;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateGroupDialog() async {
    final created = await GroupFormDialog.show(context);
    if (created == true) {
      if (mounted) {
        showUserSuccessSnackBar(context, 'Groupe créé avec succès !');
      }
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final myGroups = _groups.where((g) => g.isMember).toList();
    final discoverGroups = _groups.where((g) => !g.isMember).toList();

    final bodyContent = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: AppTabBar(
            labels: [
              'Mes groupes (${myGroups.length})',
              'Découvrir (${discoverGroups.length})',
              'Invitations (${_invitations.length})',
            ],
            selectedIndex: _tabIndex,
            onChanged: (idx) {
              setState(() => _tabIndex = idx);
              _tabController.animateTo(idx);
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildGroupList(
                      myGroups,
                      empty: 'Tu n\'as pas encore rejoint de groupe.',
                    ),
                    _buildGroupList(
                      discoverGroups,
                      empty: 'Aucun autre groupe public disponible.',
                    ),
                    _buildInvitationsList(),
                  ],
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Stack(
        children: [
          bodyContent,
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.md,
            child: FloatingActionButton.extended(
              heroTag: 'create_group_embedded_fab',
              onPressed: _showCreateGroupDialog,
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('Créer un groupe'),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          'Groupes & Communautés',
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Créer'),
      ),
      body: bodyContent,
    );
  }

  Widget _buildGroupList(List<SocialGroup> list, {required String empty}) {
    final c = context.colors;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.groups_outlined,
              title: 'Aucun groupe ici',
              subtitle: empty,
              actionLabel: 'Créer un groupe',
              onAction: _showCreateGroupDialog,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          90,
        ),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm + 2),
        itemBuilder: (_, idx) {
          final g = list[idx];
          final memberLabel =
              '${g.membersCount} membre${g.membersCount > 1 ? 's' : ''}';
          return AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md - 2,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => GroupDetailPage(group: g)),
            ).then((_) => _load()),
            child: Row(
              children: [
                UserAvatar(name: g.name, avatarUrl: g.coverUrl, radius: 21),
                const SizedBox(width: AppSpacing.md - 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.name,
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          AppBadge(
                            label: g.category.label,
                            tone: g.category == GroupCategory.project
                                ? AppSemanticTone.info
                                : AppSemanticTone.primary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.people_outline_rounded,
                            size: 13.5,
                            color: c.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            memberLabel,
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 12,
                              color: c.textSecondary,
                            ),
                          ),
                          if (g.visibility == GroupVisibility.private) ...[
                            const SizedBox(width: 10),
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 12.5,
                              color: c.textSecondary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Privé',
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: c.textSecondary,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvitationsList() {
    final c = context.colors;
    if (_invitations.isEmpty) {
      return const AppEmptyState(
        icon: Icons.mail_outline_rounded,
        title: 'Aucune invitation',
        subtitle: 'Les invitations envoyées par vos amis apparaîtront ici.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _invitations.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, idx) {
        final inv = _invitations[idx];
        return AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inv.groupName, style: context.text.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      'Invité(e) par ${inv.inviterName}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refuser',
                icon: Icon(Icons.close_rounded, color: c.error),
                onPressed: () async {
                  await SocialGroupsService.respondInvitation(
                    invitationId: inv.id,
                    accept: false,
                  );
                  _load();
                },
              ),
              IconButton(
                tooltip: 'Accepter',
                icon: Icon(Icons.check_rounded, color: c.success),
                onPressed: () async {
                  await SocialGroupsService.respondInvitation(
                    invitationId: inv.id,
                    accept: true,
                  );
                  _load();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
