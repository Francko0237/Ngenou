import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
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
  final _chatCtrl = TextEditingController();
  RealtimeChannel? _chatChannel;
  bool _loading = true;
  bool _sendingChat = false;
  List<SocialPost> _posts = [];
  List<GroupChatMessage> _messages = [];
  List<GroupTask> _tasks = [];
  List<GroupResource> _resources = [];
  List<GroupMemberInfo> _members = [];
  List<GroupJoinRequestItem> _joinRequests = [];
  List<GroupAuditEntry> _auditLogs = [];

  bool get _isProject => _group.category == GroupCategory.project;

  @override
  void initState() {
    super.initState();
    _group = widget.group;
    _tabController = TabController(length: _isProject ? 5 : 4, vsync: this);
    _load();
    _subscribeChat();
  }

  @override
  void dispose() {
    _chatChannel?.unsubscribe();
    _chatCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _subscribeChat() {
    if (!_group.isMember) return;
    _chatChannel = Supabase.instance.client
        .channel('group_chat_${_group.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'group_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: _group.id,
          ),
          callback: (_) => _reloadChatOnly(),
        )
        .subscribe();
  }

  Future<void> _reloadChatOnly() async {
    try {
      final msgs = await SocialGroupsService.fetchGroupMessages(_group.id);
      if (mounted) setState(() => _messages = msgs);
    } catch (_) {}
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
          SocialGroupsService.fetchGroupMessages(_group.id),
          SocialGroupsService.fetchMembers(_group.id),
          _isProject
              ? SocialGroupsService.fetchGroupTasks(_group.id)
              : Future.value(<GroupTask>[]),
          _isProject
              ? SocialGroupsService.fetchGroupResources(_group.id)
              : Future.value(<GroupResource>[]),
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
            _messages = results[1] as List<GroupChatMessage>;
            _members = results[2] as List<GroupMemberInfo>;
            _tasks = results[3] as List<GroupTask>;
            _resources = results[4] as List<GroupResource>;
            _joinRequests = results[5] as List<GroupJoinRequestItem>;
            _auditLogs = results[6] as List<GroupAuditEntry>;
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
        title: Row(
          children: [
            if (_group.coverUrl != null && _group.coverUrl!.isNotEmpty)
              CircleAvatar(
                radius: 14,
                backgroundImage: NetworkImage(_group.coverUrl!),
              )
            else
              Icon(
                groupIconFromKey(_group.iconKey, isProject: _isProject),
                size: 20,
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_group.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          if (_group.canManageRoles)
            IconButton(
              tooltip: 'Paramètres du groupe',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _editGroupInfoDialog,
            ),
          IconButton(
            tooltip: 'Inviter un ami',
            icon: const Icon(Icons.person_add_outlined),
            onPressed: _inviteFriendDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: [
            const Tab(text: 'Tchat'),
            const Tab(text: 'Publications'),
            if (_isProject) const Tab(text: 'Projet'),
            Tab(text: 'Membres (${_members.length})'),
            const Tab(text: 'Gouvernance'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildChatTab(),
                _buildPostsTab(),
                if (_isProject) _buildProjectTab(),
                _buildMembersTab(),
                _buildGovernanceTab(),
              ],
            ),
    );
  }

  Future<void> _sendChatMessage() async {
    final txt = _chatCtrl.text.trim();
    if (txt.isEmpty || _sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      await SocialGroupsService.sendGroupMessage(
        groupId: _group.id,
        body: txt,
      );
      _chatCtrl.clear();
      await _reloadChatOnly();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Widget _buildChatTab() {
    final myUid = AuthService.currentUser?.id;
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? const Center(
                  child: Text('Démarre la conversation du groupe !'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: _messages.length,
                  itemBuilder: (_, idx) {
                    final m = _messages[idx];
                    final isMine = m.senderId == myUid;
                    return Align(
                      alignment:
                          isMine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        constraints: const BoxConstraints(maxWidth: 420),
                        decoration: BoxDecoration(
                          color: isMine
                              ? primary.withValues(alpha: 0.16)
                              : (isDark
                                  ? const Color(0xFF1E1E26)
                                  : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMine)
                              Text(
                                m.senderName,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: primary,
                                ),
                              ),
                            Text(m.body),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_group.myStatus == 'muted')
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Tu es temporairement en sourdine dans ce groupe.',
              style: TextStyle(color: Colors.orange),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Écrire un message au groupe...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _sendChatMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sendingChat ? null : _sendChatMessage,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPostsTab() {
    return Stack(
      children: [
        if (_posts.isEmpty)
          RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'Aucune publication dans ce groupe pour l\'instant.',
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          RefreshIndicator(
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
          ),
        if (_group.myStatus != 'muted')
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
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
          ),
      ],
    );
  }

  Future<void> _editGroupInfoDialog() async {
    final nameCtrl = TextEditingController(text: _group.name);
    final descCtrl = TextEditingController(text: _group.description);
    final rulesCtrl = TextEditingController(text: _group.rules);
    var visibility = _group.visibility;
    var joinPolicy = _group.joinPolicy;
    var iconKey = _group.iconKey;
    Uint8List? logoBytes;
    String? logoName;
    bool clearLogo = false;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Modifier les infos du groupe'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nom du groupe'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Logo / Icône',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundImage: logoBytes != null
                          ? MemoryImage(logoBytes!)
                          : (!clearLogo &&
                                  _group.coverUrl != null &&
                                  _group.coverUrl!.isNotEmpty)
                              ? NetworkImage(_group.coverUrl!)
                              : null,
                      child: (logoBytes == null &&
                              (clearLogo ||
                                  _group.coverUrl == null ||
                                  _group.coverUrl!.isEmpty))
                          ? Icon(groupIconFromKey(iconKey))
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final res = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
                            withData: true,
                          );
                          if (res != null && res.files.isNotEmpty) {
                            final f = res.files.first;
                            if (f.bytes != null &&
                                f.bytes!.lengthInBytes <= 2 * 1024 * 1024) {
                              setDialogState(() {
                                logoBytes = f.bytes;
                                logoName = f.name;
                                clearLogo = false;
                              });
                            }
                          }
                        },
                        icon: const Icon(Icons.image_outlined, size: 17),
                        label: Text(
                          logoName ?? 'Importer une image',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (logoBytes != null ||
                        (!clearLogo &&
                            _group.coverUrl != null &&
                            _group.coverUrl!.isNotEmpty))
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setDialogState(() {
                          logoBytes = null;
                          logoName = null;
                          clearLogo = true;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kGroupIconOptions.map((opt) {
                    return ChoiceChip(
                      avatar: Icon(opt.icon, size: 16),
                      label: Text(opt.label, style: const TextStyle(fontSize: 11.5)),
                      selected: iconKey == opt.key,
                      onSelected: (_) => setDialogState(() => iconKey = opt.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<GroupVisibility>(
                  initialValue: visibility,
                  decoration: const InputDecoration(labelText: 'Confidentialité'),
                  items: GroupVisibility.values
                      .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        visibility = v;
                        if (v == GroupVisibility.private &&
                            joinPolicy == GroupJoinPolicy.open) {
                          joinPolicy = GroupJoinPolicy.inviteOnly;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<GroupJoinPolicy>(
                  initialValue: joinPolicy,
                  decoration: const InputDecoration(labelText: 'Adhésion'),
                  items: GroupJoinPolicy.values
                      .where(
                        (j) =>
                            visibility == GroupVisibility.public ||
                            j != GroupJoinPolicy.open,
                      )
                      .map((j) => DropdownMenuItem(value: j, child: Text(j.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => joinPolicy = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: rulesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Règles du groupe'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().length < 3) return;
                      setDialogState(() => saving = true);
                      try {
                        String? coverUrl;
                        if (logoBytes != null && logoName != null) {
                          coverUrl = await SocialGroupsService.uploadGroupLogo(
                            bytes: logoBytes!,
                            fileName: logoName!,
                          );
                        }
                        await SocialGroupsService.updateGroupInfo(
                          groupId: _group.id,
                          name: nameCtrl.text,
                          description: descCtrl.text,
                          rules: rulesCtrl.text,
                          visibility: visibility,
                          joinPolicy: joinPolicy,
                          iconKey: iconKey,
                          coverUrl: coverUrl,
                          clearCoverUrl: clearLogo && coverUrl == null,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Erreur : $e'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
    rulesCtrl.dispose();

    if (saved == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Informations et logo du groupe enregistrés !'),
            backgroundColor: Color(0xFF2ECC71),
          ),
        );
      }
      _load();
    }
  }

  Future<void> _toggleTaskWithNote(GroupTask t, bool markDone) async {
    if (!markDone) {
      await SocialGroupsService.updateGroupTaskStatus(
        taskId: t.id,
        status: 'todo',
        completionNote: '',
      );
      _load();
      return;
    }

    final noteCtrl = TextEditingController(text: t.completionNote);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terminer la tâche'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Note de réalisation (optionnel)',
            hintText: 'Ex: Module testé et validé, PR fusionnée...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    final note = noteCtrl.text;
    noteCtrl.dispose();

    if (ok == true) {
      await SocialGroupsService.updateGroupTaskStatus(
        taskId: t.id,
        status: 'done',
        completionNote: note,
      );
      _load();
    }
  }

  Future<void> _addTaskDialog() async {
    final titleCtrl = TextEditingController();
    String? assignedTo;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Nouvelle tâche'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Titre de la tâche'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: assignedTo,
                decoration: const InputDecoration(labelText: 'Assigner à'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Non assignée')),
                  ..._members.map(
                    (m) => DropdownMenuItem(
                      value: m.userId,
                      child: Text(m.username),
                    ),
                  ),
                ],
                onChanged: (v) => setDialogState(() => assignedTo = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await SocialGroupsService.createGroupTask(
                  groupId: _group.id,
                  title: titleCtrl.text,
                  assignedTo: assignedTo,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    if (ok == true) _load();
  }

  Future<void> _uploadProjectFile() async {
    final res = await FilePicker.pickFiles(withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    if (f.bytes == null) return;
    try {
      await SocialGroupsService.uploadGroupResourceFile(
        groupId: _group.id,
        title: f.name,
        bytes: f.bytes!,
        fileName: f.name,
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  Widget _buildProjectTab() {
    final doneCount = _tasks.where((t) => t.status == 'done').length;
    final progress = _tasks.isEmpty ? 0.0 : doneCount / _tasks.length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Avancement : $doneCount / ${_tasks.length} tâche(s) terminée(s)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: progress),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Tâches collaboratives',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: _addTaskDialog,
              icon: const Icon(Icons.add_task_rounded, size: 18),
              label: const Text('Ajouter'),
            ),
          ],
        ),
        if (_tasks.isEmpty)
          const Text('Aucune tâche définie pour ce projet.')
        else
          ..._tasks.map(
            (t) => Card(
              child: ListTile(
                leading: Checkbox(
                  value: t.status == 'done',
                  onChanged: (v) => _toggleTaskWithNote(t, v == true),
                ),
                title: Text(
                  t.title,
                  style: TextStyle(
                    decoration: t.status == 'done'
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (t.assignedToName != null)
                      Text('Assignée à ${t.assignedToName}'),
                    if (t.completionNote.isNotEmpty)
                      Text(
                        'Note : ${t.completionNote}',
                        style: const TextStyle(
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF2ECC71),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Ressources & Fichiers privés',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: _uploadProjectFile,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Partager fichier'),
            ),
          ],
        ),
        if (_resources.isEmpty)
          const Text('Aucun fichier partagé pour l\'instant.')
        else
          ..._resources.map(
            (r) => Card(
              child: ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: Text(r.title),
                subtitle: Text('Partagé par ${r.uploaderName}'),
                trailing: IconButton(
                  icon: const Icon(Icons.download_rounded),
                  onPressed: () async {
                    if (r.filePath != null) {
                      final url = await SocialGroupsService
                          .getGroupResourceSignedUrl(r.filePath!);
                      await launchUrl(
                        Uri.parse(url),
                        mode: LaunchMode.externalApplication,
                      );
                    } else if (r.externalUrl != null) {
                      await launchUrl(
                        Uri.parse(r.externalUrl!),
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                ),
              ),
            ),
          ),
      ],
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
        if (_group.canManageRoles) ...[
          FilledButton.tonalIcon(
            onPressed: _editGroupInfoDialog,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Modifier les infos et le logo du groupe'),
          ),
          const SizedBox(height: 12),
        ],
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
