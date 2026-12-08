import 'package:material_ui/material_ui.dart';
import '../../core/models/social_group.dart';
import '../../core/models/social_post.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/services/social_posts_service.dart';
import 'post_composer_page.dart';
import 'public_profile_page.dart';
import 'widgets/social_post_card.dart';

class GroupDetailPage extends StatefulWidget {
  final SocialGroup group;
  const GroupDetailPage({super.key, required this.group});

  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late SocialGroup _group;
  bool _loading = true;
  List<SocialPost> _posts = [];
  List<GroupMemberInfo> _members = [];
  List<GroupJoinRequestItem> _joinRequests = [];
  List<GroupAuditEntry> _auditLogs = [];

  @override
  void initState() {
    super.initState();
    _group = widget.group;
    _tabController = TabController(length: 3, vsync: this);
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
      final groups = await SocialGroupsService.fetchVisibleGroups();
      final updated = groups.firstWhere(
        (g) => g.id == _group.id,
        orElse: () => _group,
      );
      _group = updated;

      if (_group.isMember) {
        final results = await Future.wait([
          SocialPostsService.fetchGroupPosts(_group.id),
          SocialGroupsService.fetchMembers(_group.id),
          _group.canModerate
              ? SocialGroupsService.fetchPendingJoinRequests(_group.id)
              : Future.value(<GroupJoinRequestItem>[]),
          _group.canModerate
              ? SocialGroupsService.fetchAuditLogs(_group.id)
              : Future.value(<GroupAuditEntry>[]),
        ]);
        if (mounted) {
          setState(() {
            _posts = results[0] as List<SocialPost>;
            _members = results[1] as List<GroupMemberInfo>;
            _joinRequests = results[2] as List<GroupJoinRequestItem>;
            _auditLogs = results[3] as List<GroupAuditEntry>;
            _loading = false;
          });
        }
      } else {
        if (mounted) setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinOrRequest() async {
    try {
      if (_group.joinPolicy == GroupJoinPolicy.open) {
        await SocialGroupsService.joinOpenGroup(_group.id);
        await _load();
      } else if (_group.joinPolicy == GroupJoinPolicy.approval) {
        await SocialGroupsService.requestToJoinGroup(_group.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Demande d\'adhésion envoyée.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  Future<void> _inviteFriendDialog() async {
    final friendships = await SocialFriendsService.fetchMyFriendships();
    final friends = friendships
        .where((e) => e.status == 'accepted')
        .map((e) => e.otherUser)
        .toList();
    final memberIds = _members.map((m) => m.userId).toSet();
    final invitable = friends.where((f) => !memberIds.contains(f.id)).toList();

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Inviter un ami'),
        content: invitable.isEmpty
            ? const Text('Aucun ami disponible à inviter pour le moment.')
            : SizedBox(
                width: 340,
                height: 280,
                child: ListView.builder(
                  itemCount: invitable.length,
                  itemBuilder: (_, i) {
                    final f = invitable[i];
                    return ListTile(
                      title: Text(f.username),
                      trailing: TextButton(
                        onPressed: () async {
                          await SocialGroupsService.inviteUserToGroup(
                            groupId: _group.id,
                            inviteeId: f.id,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Invitation envoyée à ${f.username}.'),
                              ),
                            );
                          }
                        },
                        child: const Text('Inviter'),
                      ),
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_group.isMember) {
      return Scaffold(
        appBar: AppBar(title: Text(_group.name)),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _group.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_group.category.label} • ${_group.visibility.label} • ${_group.membersCount} membre(s)',
                style: const TextStyle(color: Colors.grey),
              ),
              if (_group.description.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(_group.description),
              ],
              if (_group.rules.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Règles du groupe',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(_group.rules),
              ],
              const SizedBox(height: 24),
              if (_group.joinPolicy == GroupJoinPolicy.inviteOnly)
                const Text('Adhésion uniquement sur invitation d\'un membre.')
              else
                FilledButton.icon(
                  onPressed: _joinOrRequest,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text(
                    _group.joinPolicy == GroupJoinPolicy.open
                        ? 'Rejoindre le groupe'
                        : 'Demander à rejoindre',
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_group.name),
        actions: [
          IconButton(
            tooltip: 'Inviter un ami',
            icon: const Icon(Icons.person_add_outlined),
            onPressed: _inviteFriendDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            const Tab(text: 'Discussions'),
            Tab(text: 'Membres (${_members.length})'),
            const Tab(text: 'Gouvernance'),
          ],
        ),
      ),
      floatingActionButton: _group.myStatus == 'muted'
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final created = await Navigator.push<SocialPost>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PostComposerPage(
                      groupId: _group.id,
                      groupName: _group.name,
                    ),
                  ),
                );
                if (created != null && mounted) {
                  setState(() => _posts.insert(0, created));
                }
              },
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Publier'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPostsTab(),
                _buildMembersTab(),
                _buildGovernanceTab(),
              ],
            ),
    );
  }

  Widget _buildPostsTab() {
    if (_posts.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('Aucune discussion dans ce groupe pour l\'instant.'),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        itemCount: _posts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, idx) => SocialPostCard(
          post: _posts[idx],
          onPostRemoved: _load,
          onAuthorBlocked: (_) => _load(),
        ),
      ),
    );
  }

  Widget _buildMembersTab() {
    final myUid = AuthService.currentUser?.id;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_group.canModerate && _joinRequests.isNotEmpty) ...[
          const Text(
            'Demandes d\'adhésion en attente',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ..._joinRequests.map(
            (r) => Card(
              child: ListTile(
                title: Text(r.username),
                subtitle: r.message.isNotEmpty ? Text(r.message) : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
                      onPressed: () async {
                        await SocialGroupsService.reviewJoinRequest(
                          requestId: r.id,
                          approve: false,
                        );
                        _load();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.check_rounded, color: Color(0xFF2ECC71)),
                      onPressed: () async {
                        await SocialGroupsService.reviewJoinRequest(
                          requestId: r.id,
                          approve: true,
                        );
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        ..._members.map((m) {
          final isMe = m.userId == myUid;
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Text(m.username.characters.first.toUpperCase()),
              ),
              title: Text(
                m.username,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${m.roleLabel}${m.status == 'muted' ? ' • En sourdine' : ''}',
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PublicProfilePage(
                    userId: m.userId,
                    initialName: m.username,
                  ),
                ),
              ),
              trailing: (!isMe && _group.canModerate && m.role != 'owner')
                  ? PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'transfer') {
                          await SocialGroupsService.transferOwnership(
                            groupId: _group.id,
                            newOwnerId: m.userId,
                          );
                        } else if (action == 'role_admin' ||
                            action == 'role_mod' ||
                            action == 'role_member') {
                          final role = action == 'role_admin'
                              ? 'admin'
                              : action == 'role_mod'
                              ? 'moderator'
                              : 'member';
                          await SocialGroupsService.moderateMember(
                            groupId: _group.id,
                            targetUserId: m.userId,
                            action: 'set_role',
                            newRole: role,
                          );
                        } else {
                          await SocialGroupsService.moderateMember(
                            groupId: _group.id,
                            targetUserId: m.userId,
                            action: action,
                            muteHours: 24,
                          );
                        }
                        _load();
                      },
                      itemBuilder: (_) => [
                        if (_group.isOwner)
                          const PopupMenuItem(
                            value: 'transfer',
                            child: Text('Transférer le rôle de Chef'),
                          ),
                        if (_group.canManageRoles) ...[
                          const PopupMenuItem(
                            value: 'role_admin',
                            child: Text('Nommer Admin'),
                          ),
                          const PopupMenuItem(
                            value: 'role_mod',
                            child: Text('Nommer Modérateur'),
                          ),
                          const PopupMenuItem(
                            value: 'role_member',
                            child: Text('Passer Membre'),
                          ),
                        ],
                        const PopupMenuItem(
                          value: 'warn',
                          child: Text('Avertir'),
                        ),
                        if (m.status != 'muted')
                          const PopupMenuItem(
                            value: 'mute',
                            child: Text('Mettre en sourdine (24h)'),
                          )
                        else
                          const PopupMenuItem(
                            value: 'unmute',
                            child: Text('Lever la sourdine'),
                          ),
                        const PopupMenuItem(
                          value: 'ban',
                          child: Text('Exclure du groupe'),
                        ),
                      ],
                    )
                  : null,
            ),
          );
        }),
      ],
    );
  }

  Widget _buildGovernanceTab() {
    final ownerInactive = DateTime.now()
            .difference(_group.ownerLastActiveAt)
            .inDays >=
        30;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Règles du groupe', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          _group.rules.isNotEmpty
              ? _group.rules
              : 'Bienveillance, entraide et respect mutuel.',
        ),
        const SizedBox(height: 16),
        if (!_group.isOwner)
          OutlinedButton.icon(
            onPressed: () async {
              await SocialGroupsService.leaveGroup(_group.id);
              if (mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.exit_to_app_rounded),
            label: const Text('Quitter le groupe'),
          ),
        if (ownerInactive &&
            (_group.myRole == 'admin' || _group.myRole == 'moderator')) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () async {
              await SocialGroupsService.claimInactiveOwnership(_group.id);
              _load();
            },
            icon: const Icon(Icons.admin_panel_settings_rounded),
            label: const Text('Reprendre la direction (chef inactif > 30j)'),
          ),
        ],
        if (_group.canModerate) ...[
          const SizedBox(height: 20),
          const Text(
            'Journal de modération',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (_auditLogs.isEmpty)
            const Text('Aucune action enregistrée.')
          else
            ..._auditLogs.map(
              (log) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${log.action} • ${log.actorName}'
                  '${log.targetName != null ? ' → ${log.targetName}' : ''}',
                ),
                subtitle: log.details.isNotEmpty ? Text(log.details) : null,
              ),
            ),
        ],
      ],
    );
  }
}
