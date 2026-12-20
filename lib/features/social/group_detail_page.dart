import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_group.dart';
import '../../core/models/social_post.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/chat_media_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'post_composer_page.dart';
import 'public_profile_page.dart';
import 'widgets/group_form_dialog.dart';
import 'widgets/rich_chat_widgets.dart';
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
  int _tabIndex = 0;
  final _chatCtrl = TextEditingController();
  RealtimeChannel? _chatChannel;
  bool _loading = true;
  bool _sendingChat = false;
  List<SocialPost> _posts = [];
  List<GroupChatMessage> _messages = [];
  ChatMessageModel? _replyTo;
  final ScrollController _chatScrollCtrl = ScrollController();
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
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
    _load();
    _subscribeChat();
  }

  @override
  void dispose() {
    _chatChannel?.unsubscribe();
    _chatCtrl.dispose();
    _chatScrollCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _subscribeChat() {
    if (!_group.isMember) return;
    _chatChannel = Supabase.instance.client
        .channel('group_chat_${_group.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: _group.id,
          ),
          callback: (_) => _reloadChatOnly(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_message_reactions',
          callback: (_) => _reloadChatOnly(),
        )
        .subscribe();
  }

  Future<void> _reloadChatOnly() async {
    try {
      final msgs = await SocialGroupsService.fetchGroupMessages(_group.id);
      if (mounted) {
        setState(() => _messages = msgs);
        _scrollChatToBottom();
      }
    } catch (_) {}
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollCtrl.hasClients) {
        _chatScrollCtrl.animateTo(
          _chatScrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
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
          showUserSuccessSnackBar(
            context,
            context.tRead('social_chat.join_request_sent'),
          );
        }
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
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
        title: Text(ctx.tRead('social_chat.invite_friend_title')),
        content: invitable.isEmpty
            ? Text(ctx.tRead('social_chat.invite_no_friends'))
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
                                content: Text(
                                  context.tRead(
                                    'social_chat.invitation_sent_to',
                                    {'name': f.username},
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                        child: Text(ctx.tRead('social_chat.invite_action')),
                      ),
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tRead('common.close')),
          ),
        ],
      ),
    );
  }

  String _categoryLabel(BuildContext context, GroupCategory cat) {
    return switch (cat) {
      GroupCategory.community => context.t('social_chat.cat_community'),
      GroupCategory.project => context.t('social_chat.cat_project'),
    };
  }

  String _visibilityLabel(BuildContext context, GroupVisibility v) {
    return switch (v) {
      GroupVisibility.public => context.t('social_chat.vis_public'),
      GroupVisibility.private => context.t('social_chat.vis_private'),
    };
  }

  String _memberRoleLabel(BuildContext context, String role) {
    return switch (role) {
      'owner' => context.t('social_chat.role_owner'),
      'admin' => context.t('social_chat.role_admin'),
      'moderator' => context.t('social_chat.role_moderator'),
      _ => context.t('social_chat.role_member'),
    };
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
                '${_categoryLabel(context, _group.category)} • ${_visibilityLabel(context, _group.visibility)} • ${context.t('social_chat.members_short', {'count': '${_group.membersCount}'})}',
                style: const TextStyle(color: Colors.grey),
              ),
              if (_group.description.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(_group.description),
              ],
              if (_group.rules.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  context.t('social_chat.group_rules_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(_group.rules),
              ],
              const SizedBox(height: 24),
              if (_group.joinPolicy == GroupJoinPolicy.inviteOnly)
                Text(context.t('social_chat.join_invite_only_hint'))
              else
                FilledButton.icon(
                  onPressed: _joinOrRequest,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text(
                    _group.joinPolicy == GroupJoinPolicy.open
                        ? context.t('social_chat.join_group_btn')
                        : context.t('social_chat.request_to_join_btn'),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final tabLabels = [
      context.t('social_chat.tab_posts'),
      context.t('social_chat.tab_chat'),
      if (_isProject) context.t('social_chat.tab_project'),
      context.t('social_chat.tab_members_count', {
        'count': '${_members.length}',
      }),
      context.t('social_chat.tab_governance'),
    ];

    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: Row(
          children: [
            UserAvatar(
              name: _group.name,
              avatarUrl: _group.coverUrl,
              radius: 14,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                _group.name,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_group.canManageRoles)
            IconButton(
              tooltip: context.t('social_chat.group_settings_title'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: _editGroupInfoDialog,
            ),
          IconButton(
            tooltip: context.t('social_chat.invite_friend_title'),
            icon: const Icon(Icons.person_add_outlined),
            onPressed: _inviteFriendDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: AppTabBar(
              labels: tabLabels,
              selectedIndex: _tabIndex,
              scrollable: true,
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
                      _buildPostsTab(),
                      _buildChatTab(),
                      if (_isProject) _buildProjectTab(),
                      _buildMembersTab(),
                      _buildGovernanceTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendChatText(String txt) async {
    if (txt.isEmpty || _sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      await SocialGroupsService.sendGroupMessage(
        groupId: _group.id,
        body: txt,
        replyToId: _replyTo?.id,
      );
      _chatCtrl.clear();
      if (mounted) setState(() => _replyTo = null);
      await _reloadChatOnly();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Future<void> _sendChatMedia({
    required Uint8List bytes,
    required String fileName,
    required String messageType,
    String? contentType,
    int? durationMs,
  }) async {
    if (_sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      final url = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: fileName,
        folder: 'groups/${_group.id}',
        contentType: contentType,
      );
      final label = switch (messageType) {
        'image' => '📷 Image',
        'voice' => '🎤 ${AppL10n.tr('social_chat.media_voice')}',
        'audio' => '🎵 $fileName',
        _ => '📄 $fileName',
      };
      await SocialGroupsService.sendGroupMessage(
        groupId: _group.id,
        body: label,
        messageType: messageType,
        mediaUrl: url,
        mediaName: fileName,
        mediaDurationMs: durationMs,
        replyToId: _replyTo?.id,
      );
      if (mounted) setState(() => _replyTo = null);
      await _reloadChatOnly();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  ChatMessageModel _toGroupChatModel(GroupChatMessage m) {
    GroupChatMessage? parent;
    if (m.replyToId != null) {
      for (final item in _messages) {
        if (item.id == m.replyToId) {
          parent = item;
          break;
        }
      }
    }
    String previewOf(GroupChatMessage msg) {
      return switch (msg.messageType) {
        'image' => '📷 ${context.t('social_chat.media_image')}',
        'document' =>
          '📄 ${msg.mediaName ?? context.t('social_chat.media_document_fallback')}',
        'audio' =>
          '🎵 ${msg.mediaName ?? context.t('social_chat.media_audio_fallback')}',
        'voice' => '🎤 ${context.t('social_chat.media_voice')}',
        _ => msg.body,
      };
    }

    return ChatMessageModel(
      id: m.id,
      senderId: m.senderId,
      senderName: m.senderName,
      body: m.body,
      messageType: m.messageType,
      mediaUrl: m.mediaUrl,
      mediaName: m.mediaName,
      mediaDurationMs: m.mediaDurationMs,
      replyToId: m.replyToId,
      replyToSenderName: parent?.senderName,
      replyToPreview: parent == null ? null : previewOf(parent),
      isDelivered: m.readBy.any((uid) => uid != m.senderId),
      isRead: m.readBy.any((uid) => uid != m.senderId),
      reactions: m.reactions,
      createdAt: m.createdAt,
    );
  }

  Widget _buildChatTab() {
    final myUid = AuthService.currentUser?.id ?? '';

    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? Center(child: Text(context.t('social_chat.group_chat_empty')))
              : ListView.builder(
                  controller: _chatScrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: _messages.length,
                  itemBuilder: (_, idx) {
                    final m = _messages[idx];
                    final showDate =
                        idx == 0 ||
                        !isSameChatDay(
                          _messages[idx - 1].createdAt,
                          m.createdAt,
                        );
                    final model = _toGroupChatModel(m);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDate) ChatDateDivider(date: m.createdAt),
                        ChatMessageBubble(
                          message: model,
                          myUid: myUid,
                          showSenderName: true,
                          onTapSender: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PublicProfilePage(
                                userId: m.senderId,
                                initialName: m.senderName,
                              ),
                            ),
                          ),
                          onReply: () => setState(() => _replyTo = model),
                          onToggleReaction: (emoji) async {
                            await SocialGroupsService.toggleGroupMessageReaction(
                              messageId: m.id,
                              emoji: emoji,
                            );
                            _reloadChatOnly();
                          },
                        ),
                      ],
                    );
                  },
                ),
        ),
        if (_group.myStatus == 'muted')
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm + 4),
            child: Text(
              context.t('social_chat.muted_notice'),
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.warning,
              ),
            ),
          )
        else
          ChatComposerBar(
            controller: _chatCtrl,
            hintText: context.t('social_chat.group_chat_hint'),
            sending: _sendingChat,
            replyTo: _replyTo,
            onCancelReply: () => setState(() => _replyTo = null),
            onSendText: _sendChatText,
            onSendMedia: _sendChatMedia,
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
              children: [
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(context.t('social_chat.group_posts_empty')),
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
              label: Text(context.t('common.publish')),
            ),
          ),
      ],
    );
  }

  Future<void> _editGroupInfoDialog() async {
    final saved = await GroupFormDialog.show(context, existing: _group);
    if (saved == true) {
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.group_info_saved'),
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
        title: Text(ctx.tRead('social_chat.complete_task_title')),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: ctx.tRead('social_chat.completion_note_label'),
            hintText: ctx.tRead('social_chat.completion_note_hint'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('social_chat.validate_btn')),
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
          title: Text(ctx.tRead('social_chat.new_task_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: InputDecoration(
                  labelText: ctx.tRead('social_chat.task_title_label'),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: assignedTo,
                decoration: InputDecoration(
                  labelText: ctx.tRead('social_chat.assign_to_label'),
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(ctx.tRead('social_chat.unassigned')),
                  ),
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
              child: Text(ctx.tRead('common.cancel')),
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
              child: Text(ctx.tRead('social_chat.add_btn')),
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
      if (mounted) showUserErrorSnackBar(context, e);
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
            padding: const EdgeInsets.all(AppSpacing.cardPadding - 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('social_chat.project_progress', {
                    'done': '$doneCount',
                    'total': '${_tasks.length}',
                  }),
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                LinearProgressIndicator(value: progress),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm + 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.t('social_chat.collab_tasks_title'),
              style: context.text.titleSmall,
            ),
            TextButton.icon(
              onPressed: _addTaskDialog,
              icon: const Icon(Icons.add_task_rounded, size: 18),
              label: Text(context.t('social_chat.add_btn')),
            ),
          ],
        ),
        if (_tasks.isEmpty)
          Text(
            context.t('social_chat.no_project_tasks'),
            style: context.text.bodyMedium,
          )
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
                      Text(
                        context.t('social_chat.assigned_to', {
                          'name': t.assignedToName!,
                        }),
                      ),
                    if (t.completionNote.isNotEmpty)
                      Text(
                        context.t('social_chat.note_prefix', {
                          'note': t.completionNote,
                        }),
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: context.colors.success,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.t('social_chat.resources_title'),
              style: context.text.titleSmall,
            ),
            TextButton.icon(
              onPressed: _uploadProjectFile,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(context.t('social_chat.share_file_btn')),
            ),
          ],
        ),
        if (_resources.isEmpty)
          Text(
            context.t('social_chat.no_shared_files'),
            style: context.text.bodyMedium,
          )
        else
          ..._resources.map(
            (r) => Card(
              child: ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: Text(r.title),
                subtitle: Text(
                  context.t('social_chat.shared_by', {
                    'name': r.uploaderName,
                  }),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.download_rounded),
                  onPressed: () async {
                    if (r.filePath != null) {
                      final url =
                          await SocialGroupsService.getGroupResourceSignedUrl(
                            r.filePath!,
                          );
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
          Text(
            context.t('social_chat.pending_join_requests'),
            style: context.text.titleSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._joinRequests.map(
            (r) => Card(
              child: ListTile(
                title: Text(r.username),
                subtitle: r.message.isNotEmpty ? Text(r.message) : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: context.colors.error,
                      ),
                      onPressed: () async {
                        await SocialGroupsService.reviewJoinRequest(
                          requestId: r.id,
                          approve: false,
                        );
                        _load();
                      },
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.check_rounded,
                        color: context.colors.success,
                      ),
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
          const SizedBox(height: AppSpacing.md),
        ],
        ..._members.map((m) {
          final isMe = m.userId == myUid;
          return Card(
            child: ListTile(
              leading: UserAvatar(
                name: m.username,
                avatarUrl: null,
                radius: 20,
              ),
              title: Text(
                m.username,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_memberRoleLabel(context, m.role)}${m.status == 'muted' ? context.t('social_chat.muted_suffix') : ''}',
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
                      itemBuilder: (menuCtx) => [
                        if (_group.isOwner)
                          PopupMenuItem(
                            value: 'transfer',
                            child: Text(
                              menuCtx.tRead(
                                'social_chat.action_transfer_owner',
                              ),
                            ),
                          ),
                        if (_group.canManageRoles) ...[
                          PopupMenuItem(
                            value: 'role_admin',
                            child: Text(
                              menuCtx.tRead('social_chat.action_make_admin'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'role_mod',
                            child: Text(
                              menuCtx.tRead('social_chat.action_make_mod'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'role_member',
                            child: Text(
                              menuCtx.tRead('social_chat.action_make_member'),
                            ),
                          ),
                        ],
                        PopupMenuItem(
                          value: 'warn',
                          child: Text(menuCtx.tRead('social_chat.action_warn')),
                        ),
                        if (m.status != 'muted')
                          PopupMenuItem(
                            value: 'mute',
                            child: Text(
                              menuCtx.tRead('social_chat.action_mute_24h'),
                            ),
                          )
                        else
                          PopupMenuItem(
                            value: 'unmute',
                            child: Text(
                              menuCtx.tRead('social_chat.action_unmute'),
                            ),
                          ),
                        PopupMenuItem(
                          value: 'ban',
                          child: Text(menuCtx.tRead('social_chat.action_ban')),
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
    final ownerInactive =
        DateTime.now().difference(_group.ownerLastActiveAt).inDays >= 30;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          context.t('social_chat.group_rules_title'),
          style: context.text.titleSmall,
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        Text(
          _group.rules.isNotEmpty
              ? _group.rules
              : context.t('social_chat.default_group_rules'),
        ),
        const SizedBox(height: 16),
        if (_group.canManageRoles) ...[
          FilledButton.tonalIcon(
            onPressed: _editGroupInfoDialog,
            icon: const Icon(Icons.edit_outlined),
            label: Text(context.t('social_chat.edit_group_info_btn')),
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
            label: Text(context.t('social_chat.leave_group_btn')),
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
            label: Text(context.t('social_chat.claim_ownership_btn')),
          ),
        ],
        if (_group.canModerate) ...[
          const SizedBox(height: 20),
          Text(
            context.t('social_chat.moderation_log_title'),
            style: context.text.titleSmall,
          ),
          const SizedBox(height: 8),
          if (_auditLogs.isEmpty)
            Text(context.t('social_chat.no_audit_logs'))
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
