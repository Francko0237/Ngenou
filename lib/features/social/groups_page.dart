import 'package:material_ui/material_ui.dart';
import '../../core/models/social_group.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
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
    final myGroups = _groups.where((g) => g.isMember).toList();
    final discoverGroups = _groups.where((g) => !g.isMember).toList();

    final bodyContent = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: NgenouPillTabs(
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
            left: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'create_group_embedded_fab',
              onPressed: _showCreateGroupDialog,
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('Créer un groupe'),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: ngenouBgColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: const Text(
          'Groupes & Communautés',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Créer'),
      ),
      body: bodyContent,
    );
  }

  Widget _buildGroupList(List<SocialGroup> list, {required String empty}) {
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 36),
            NgenouEmptyState(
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final g = list[idx];
          final primary = Theme.of(context).primaryColor;
          return NgenouCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => GroupDetailPage(group: g)),
            ).then((_) => _load()),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: primary.withValues(alpha: 0.14),
                  backgroundImage:
                      (g.coverUrl != null && g.coverUrl!.isNotEmpty)
                          ? NetworkImage(g.coverUrl!)
                          : null,
                  child: (g.coverUrl == null || g.coverUrl!.isEmpty)
                      ? Icon(
                          groupIconFromKey(
                            g.iconKey,
                            isProject: g.category == GroupCategory.project,
                          ),
                          color: primary,
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (g.visibility == GroupVisibility.private)
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Icon(Icons.lock_outline_rounded, size: 15),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${g.category.label} • ${g.membersCount} membre(s)'
                        '${g.description.isNotEmpty ? ' — ${g.description}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white60
                              : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvitationsList() {
    if (_invitations.isEmpty) {
      return const NgenouEmptyState(
        icon: Icons.mail_outline_rounded,
        title: 'Aucune invitation',
        subtitle:
            'Les invitations envoyées par vos amis apparaîtront ici.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _invitations.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final inv = _invitations[idx];
        return Card(
          child: ListTile(
            title: Text(
              inv.groupName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('Invité(e) par ${inv.inviterName}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Refuser',
                  icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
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
                  icon: const Icon(
                    Icons.check_rounded,
                    color: Color(0xFF2ECC71),
                  ),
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
          ),
        );
      },
    );
  }
}
