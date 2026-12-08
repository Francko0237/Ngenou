import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/social_group.dart';
import '../../core/services/social_groups_service.dart';
import 'group_detail_page.dart';

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _loading = true;
  List<SocialGroup> _groups = [];
  List<GroupInvitationItem> _invitations = [];

  @override
  void initState() {
    super.initState();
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
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final rulesCtrl = TextEditingController();
    var category = GroupCategory.community;
    var visibility = GroupVisibility.public;
    var joinPolicy = GroupJoinPolicy.open;
    var iconKey = 'groups';
    Uint8List? logoBytes;
    String? logoName;
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Créer un groupe'),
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
                      backgroundImage:
                          logoBytes != null ? MemoryImage(logoBytes!) : null,
                      child: logoBytes == null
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
                    if (logoBytes != null)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setDialogState(() {
                          logoBytes = null;
                          logoName = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kGroupIconOptions.map((opt) {
                    final selected = iconKey == opt.key;
                    return ChoiceChip(
                      avatar: Icon(opt.icon, size: 16),
                      label: Text(opt.label, style: const TextStyle(fontSize: 11.5)),
                      selected: selected,
                      onSelected: (_) => setDialogState(() => iconKey = opt.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<GroupCategory>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Catégorie'),
                  items: GroupCategory.values
                      .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        category = v;
                        if (v == GroupCategory.project && iconKey == 'groups') {
                          iconKey = 'rocket';
                        }
                      });
                    }
                  },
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
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Règles du groupe (optionnel)',
                  ),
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
                        await SocialGroupsService.createGroup(
                          name: nameCtrl.text,
                          description: descCtrl.text,
                          category: category,
                          visibility: visibility,
                          joinPolicy: joinPolicy,
                          rules: rulesCtrl.text,
                          iconKey: iconKey,
                          coverUrl: coverUrl,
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
                  : const Text('Créer'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    descCtrl.dispose();
    rulesCtrl.dispose();

    if (created == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Groupe créé avec succès !'),
            backgroundColor: Color(0xFF2ECC71),
          ),
        );
      }
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final myGroups = _groups.where((g) => g.isMember).toList();
    final discoverGroups = _groups.where((g) => !g.isMember).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Groupes & Communautés'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Mes groupes (${myGroups.length})'),
            Tab(text: 'Découvrir (${discoverGroups.length})'),
            Tab(text: 'Invitations (${_invitations.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Créer'),
      ),
      body: _loading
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
    );
  }

  Widget _buildGroupList(List<SocialGroup> list, {required String empty}) {
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(empty, textAlign: TextAlign.center)),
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
          return Card(
            child: ListTile(
              leading: CircleAvatar(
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
                      )
                    : null,
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      g.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (g.visibility == GroupVisibility.private)
                    const Icon(Icons.lock_outline_rounded, size: 15),
                ],
              ),
              subtitle: Text(
                '${g.category.label} • ${g.membersCount} membre(s)'
                '${g.description.isNotEmpty ? ' — ${g.description}' : ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => GroupDetailPage(group: g)),
              ).then((_) => _load()),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvitationsList() {
    if (_invitations.isEmpty) {
      return const Center(child: Text('Aucune invitation en attente.'));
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
