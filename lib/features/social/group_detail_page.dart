import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_group.dart';
import '../../core/models/social_post.dart';
import 'package:provider/provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/call_service.dart';
import '../../core/services/chat_media_service.dart';
import '../../core/services/chat_sound_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/media_offline_cache_service.dart';
import '../../core/services/offline_message_queue_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/services/social_unread_service.dart';
import '../../core/utils/error_formatter.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_popup_menu.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/fullscreen_image_viewer.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'call_screen_page.dart';
import 'post_composer_page.dart';
import 'public_profile_page.dart';
import 'widgets/group_form_dialog.dart';
import 'widgets/in_app_pdf_viewer_page.dart';
import 'widgets/post_card.dart';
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
  final _composerFocusNode = FocusNode();
  RealtimeChannel? _chatChannel;
  bool _loading = true;
  bool _sendingChat = false;
  final Set<String> _pendingGroupMsgIds = {};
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

  int _lastQueueSentRev = 0;

  @override
  void initState() {
    super.initState();
    _group = widget.group;
    _tabController = TabController(length: _isProject ? 5 : 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() => _tabIndex = _tabController.index);
        _syncChatPresence();
      }
    });
    _lastQueueSentRev = OfflineMessageQueueService.instance.sentRevision;
    OfflineMessageQueueService.instance.addListener(_onOfflineQueueChanged);
    OfflineMessageQueueService.instance.init();
    _initOfflineThenLoad();
    _subscribeChat();
    CallService.instance.refreshActiveGroupCall(_group.id);
    CallService.instance.addListener(_onCallStateChanged);
  }

  void _onCallStateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _startGroupCall({required bool video}) async {
    if (!requireOnline(context)) return;
    final memberIds = _members
        .where((m) => m.status != 'banned')
        .map((m) => m.userId)
        .toList();
    final ok = await CallService.instance.startOrJoinGroupCall(
      group: _group,
      video: video,
      memberIds: memberIds,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const CallScreenPage()),
      );
    } else {
      showUserErrorSnackBar(
        context,
        CallService.instance.lastError ?? context.tRead('calls.call_failed'),
      );
    }
  }

  void _onOfflineQueueChanged() {
    if (!mounted) return;
    final currentRev = OfflineMessageQueueService.instance.sentRevision;
    if (currentRev != _lastQueueSentRev) {
      _lastQueueSentRev = currentRev;
      _reloadChatOnly();
    } else {
      setState(() {});
    }
  }

  Future<void> _initOfflineThenLoad() async {
    await _hydrateOfflineGroupData();
    if (!mounted) return;
    await _load();
  }

  void _syncChatPresence() {
    final key = 'group_${_group.id}';
    if (_tabIndex == 1 && _group.isMember) {
      ChatSoundService.instance.enterConversation(key);
      SocialUnreadService.instance.markGroupRead(_group.id);
    } else {
      ChatSoundService.instance.leaveConversation(key);
    }
  }

  Future<void> _hydrateOfflineGroupData() async {
    try {
      final cachedGroups = await SocialGroupsService.getCachedVisibleGroups();
      final cachedGroup = cachedGroups
          .where((g) => g.id == _group.id)
          .cast<SocialGroup?>()
          .firstOrNull;
      if (cachedGroup != null) {
        _group = cachedGroup;
      }

      if (_group.isMember) {
        final results = await Future.wait([
          SocialPostsService.getCachedGroupPosts(_group.id),
          SocialGroupsService.getCachedGroupMessages(_group.id),
          SocialGroupsService.getCachedMembers(_group.id),
          _isProject
              ? SocialGroupsService.getCachedGroupTasks(_group.id)
              : Future.value(<GroupTask>[]),
          _isProject
              ? SocialGroupsService.getCachedGroupResources(_group.id)
              : Future.value(<GroupResource>[]),
          _group.canModerate
              ? SocialGroupsService.getCachedPendingJoinRequests(_group.id)
              : Future.value(<GroupJoinRequestItem>[]),
          _group.canModerate
              ? SocialGroupsService.getCachedAuditLogs(_group.id)
              : Future.value(<GroupAuditEntry>[]),
        ]);
        if (!mounted) return;
        setState(() {
          if ((results[0] as List<SocialPost>).isNotEmpty) {
            _posts = results[0] as List<SocialPost>;
          }
          if ((results[1] as List<GroupChatMessage>).isNotEmpty) {
            _messages = results[1] as List<GroupChatMessage>;
          }
          if ((results[2] as List<GroupMemberInfo>).isNotEmpty) {
            _members = results[2] as List<GroupMemberInfo>;
          }
          if ((results[3] as List<GroupTask>).isNotEmpty) {
            _tasks = results[3] as List<GroupTask>;
          }
          if ((results[4] as List<GroupResource>).isNotEmpty) {
            _resources = results[4] as List<GroupResource>;
          }
          if ((results[5] as List<GroupJoinRequestItem>).isNotEmpty) {
            _joinRequests = results[5] as List<GroupJoinRequestItem>;
          }
          if ((results[6] as List<GroupAuditEntry>).isNotEmpty) {
            _auditLogs = results[6] as List<GroupAuditEntry>;
          }
          _loading = false;
        });
        if (_messages.isNotEmpty) _scrollChatToBottom();
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    CallService.instance.removeListener(_onCallStateChanged);
    OfflineMessageQueueService.instance.removeListener(_onOfflineQueueChanged);
    ChatSoundService.instance.leaveConversation('group_${_group.id}');
    _chatChannel?.unsubscribe();
    _chatCtrl.dispose();
    _composerFocusNode.dispose();
    _chatScrollCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _startReply(ChatMessageModel model) {
    setState(() => _replyTo = model);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composerFocusNode.requestFocus();
    });
  }

  Future<void> _toggleGroupReaction(GroupChatMessage m, String emoji) async {
    final myUid = AuthService.currentUser?.id ?? '';
    if (m.id.startsWith('temp_') || myUid.isEmpty) return;
    if (!requireOnline(context)) return;
    final previous = List<GroupChatMessage>.from(_messages);
    final nextReactions = applySingleUserReaction(m.reactions, myUid, emoji);
    setState(() {
      _messages = _messages
          .map((item) => item.id == m.id ? item.copyWith(reactions: nextReactions) : item)
          .toList();
    });
    try {
      await SocialGroupsService.toggleGroupMessageReaction(
        messageId: m.id,
        emoji: emoji,
      );
      _reloadChatOnly();
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = previous);
      showUserErrorSnackBar(context, e);
    }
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
        final myUid = AuthService.currentUser?.id ?? '';
        final prevCount = _messages.length;
        final prevLastId = _messages.isNotEmpty ? _messages.last.id : null;
        final nextLastId = msgs.isNotEmpty ? msgs.last.id : null;
        final hasNewMessage = msgs.length > prevCount || nextLastId != prevLastId;
        final receivedNewFromOther =
            hasNewMessage &&
            msgs.isNotEmpty &&
            msgs.last.senderId != myUid &&
            msgs.last.id != prevLastId;
        setState(() => _messages = msgs);
        if (receivedNewFromOther && _tabIndex == 1) {
          ChatSoundService.instance.playReceivedInChat();
          SocialUnreadService.instance.markGroupRead(_group.id);
        }
        if (hasNewMessage) {
          _scrollChatToBottom();
        }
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

  Future<void> _load({bool forceRefresh = false}) async {
    bool online = true;
    try {
      online = Provider.of<ConnectivityService>(context, listen: false).hasConnection;
    } catch (_) {
      online = true;
    }
    if (!online) {
      if (mounted && _loading) setState(() => _loading = false);
      return;
    }

    try {
      final groups = await SocialGroupsService.fetchVisibleGroups(
        forceRefresh: forceRefresh,
      );
      final updated = groups.firstWhere(
        (g) => g.id == _group.id,
        orElse: () => _group,
      );
      _group = updated;

      if (_group.isMember) {
        final results = await Future.wait([
          SocialPostsService.fetchGroupPosts(
            _group.id,
            forceRefresh: forceRefresh,
          ).catchError((_) => _posts),
          SocialGroupsService.fetchGroupMessages(
            _group.id,
          ).catchError((_) => _messages),
          SocialGroupsService.fetchMembers(
            _group.id,
          ).catchError((_) => _members),
          _isProject
              ? SocialGroupsService.fetchGroupTasks(
                  _group.id,
                ).catchError((_) => _tasks)
              : Future.value(<GroupTask>[]),
          _isProject
              ? SocialGroupsService.fetchGroupResources(
                  _group.id,
                ).catchError((_) => _resources)
              : Future.value(<GroupResource>[]),
          _group.canModerate
              ? SocialGroupsService.fetchPendingJoinRequests(
                  _group.id,
                ).catchError((_) => _joinRequests)
              : Future.value(<GroupJoinRequestItem>[]),
          _group.canModerate
              ? SocialGroupsService.fetchAuditLogs(
                  _group.id,
                ).catchError((_) => _auditLogs)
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
    if (!requireOnline(context)) return;
    try {
      if (_group.joinPolicy == GroupJoinPolicy.open) {
        await SocialGroupsService.joinOpenGroup(_group.id);
        await _load(forceRefresh: true);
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
    if (!requireOnline(context)) return;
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
                      leading: UserAvatar(
                        name: f.username,
                        avatarUrl: f.avatarUrl,
                        radius: 18,
                      ),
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

  Future<void> _openGroupPostComposer() async {
    if (!requireOnline(context)) return;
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

  String _joinPolicyLabel(BuildContext context, GroupJoinPolicy j) {
    return switch (j) {
      GroupJoinPolicy.open => context.t('social_chat.join_open'),
      GroupJoinPolicy.approval => context.t('social_chat.join_approval'),
      GroupJoinPolicy.inviteOnly => context.t('social_chat.join_invite_only'),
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

  AppSemanticTone _memberRoleTone(String role) {
    return switch (role) {
      'owner' => AppSemanticTone.question,
      'admin' => AppSemanticTone.info,
      'moderator' => AppSemanticTone.success,
      _ => AppSemanticTone.neutral,
    };
  }

  List<String> _parseRules(String raw) {
    final source = raw.trim().isNotEmpty
        ? raw.trim()
        : context.t('social_chat.default_group_rules');
    final blocks = source
        .split(RegExp(r'\n\s*\n+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (blocks.length > 1) return blocks;
    final lines = source
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return lines.isEmpty ? [source] : lines;
  }

  ({String label, IconData icon, Color color}) _auditMeta(
    BuildContext context,
    String rawAction,
  ) {
    final c = context.colors;
    final action = rawAction.toLowerCase().trim();
    return switch (action) {
      'group_created' => (
        label: context.t('social_chat.audit_group_created'),
        icon: Icons.rocket_launch_outlined,
        color: c.primary,
      ),
      'group_updated' || 'update_group' => (
        label: context.t('social_chat.audit_group_updated'),
        icon: Icons.tune_rounded,
        color: c.info,
      ),
      'warn' || 'member_warned' => (
        label: context.t('social_chat.audit_member_warned'),
        icon: Icons.warning_amber_rounded,
        color: c.warning,
      ),
      'mute' || 'member_muted' => (
        label: context.t('social_chat.audit_member_muted'),
        icon: Icons.volume_off_rounded,
        color: c.warning,
      ),
      'unmute' || 'member_unmuted' => (
        label: context.t('social_chat.audit_member_unmuted'),
        icon: Icons.volume_up_rounded,
        color: c.success,
      ),
      'ban' || 'member_banned' => (
        label: context.t('social_chat.audit_member_banned'),
        icon: Icons.block_rounded,
        color: c.error,
      ),
      'set_role' || 'role_changed' => (
        label: context.t('social_chat.audit_role_changed'),
        icon: Icons.admin_panel_settings_outlined,
        color: c.info,
      ),
      'transfer_ownership' => (
        label: context.t('social_chat.audit_ownership_transferred'),
        icon: Icons.swap_horiz_rounded,
        color: c.questionBadge,
      ),
      'claim_ownership' => (
        label: context.t('social_chat.audit_ownership_claimed'),
        icon: Icons.workspace_premium_outlined,
        color: c.questionBadge,
      ),
      'approve_join' || 'join_approved' => (
        label: context.t('social_chat.audit_join_approved'),
        icon: Icons.check_circle_outline_rounded,
        color: c.success,
      ),
      'reject_join' || 'join_rejected' => (
        label: context.t('social_chat.audit_join_rejected'),
        icon: Icons.cancel_outlined,
        color: c.error,
      ),
      _ => (
        label: rawAction
            .replaceAll('_', ' ')
            .replaceFirstMapped(
              RegExp(r'^[a-z]'),
              (m) => m.group(0)!.toUpperCase(),
            ),
        icon: Icons.history_rounded,
        color: c.textSecondary,
      ),
    };
  }

  String _formatShortDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$dd/$mm • $hh:$min';
  }

  Widget _buildGroupEmblem({required double size}) {
    final c = context.colors;
    final cover = _group.coverUrl;
    if (cover != null && cover.trim().isNotEmpty) {
      return UserAvatar(
        name: _group.name,
        avatarUrl: cover,
        radius: size / 2,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(color: c.primary.withValues(alpha: 0.25)),
      ),
      child: Icon(
        groupIconFromKey(_group.iconKey, isProject: _isProject),
        color: c.primary,
        size: size * 0.52,
      ),
    );
  }

  Widget _buildGroupHeroCard({bool compact = false}) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final membersCount =
        _members.isNotEmpty ? _members.length : _group.membersCount;

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.primary.withValues(alpha: isDark ? 0.16 : 0.08),
            c.cardSurface,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
        boxShadow: isDark ? null : AppShadows.cardLight(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildGroupEmblem(size: compact ? 48 : 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _group.name,
                      style: context.text.titleLarge?.copyWith(
                        fontSize: compact ? 17 : 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_group.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _group.description.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: c.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              AppBadge(
                label: _categoryLabel(context, _group.category),
                icon: _isProject
                    ? Icons.rocket_launch_outlined
                    : Icons.groups_outlined,
                tone: _isProject
                    ? AppSemanticTone.success
                    : AppSemanticTone.primary,
              ),
              AppBadge(
                label: _visibilityLabel(context, _group.visibility),
                icon: _group.visibility == GroupVisibility.public
                    ? Icons.public_rounded
                    : Icons.lock_outline_rounded,
                tone: _group.visibility == GroupVisibility.public
                    ? AppSemanticTone.info
                    : AppSemanticTone.warning,
              ),
              AppBadge(
                label: context.t('social_chat.members_short', {
                  'count': '$membersCount',
                }),
                icon: Icons.people_outline_rounded,
                tone: AppSemanticTone.neutral,
              ),
              if (_group.myRole != null && _group.myRole != 'member')
                AppBadge(
                  label: _memberRoleLabel(context, _group.myRole!),
                  icon: _group.isOwner
                      ? Icons.workspace_premium_outlined
                      : Icons.shield_outlined,
                  tone: _memberRoleTone(_group.myRole!),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopSidebar() {
    final c = context.colors;
    final membersCount =
        _members.isNotEmpty ? _members.length : _group.membersCount;
    final rulesList = _parseRules(_group.rules);

    Widget statTile(IconData icon, String label, String value) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: c.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge?.copyWith(fontSize: 12.5),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: 300,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: c.primary),
                      const SizedBox(width: 8),
                      Text(
                        context.t('social_chat.group_about_title'),
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (_group.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _group.description.trim(),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: statTile(
                          Icons.people_outline_rounded,
                          context.t('social_chat.tab_members_count', {
                            'count': '',
                          }).replaceAll('()', '').trim(),
                          '$membersCount',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: statTile(
                          Icons.article_outlined,
                          context.t('social_chat.tab_posts'),
                          '${_posts.length}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: statTile(
                          _group.visibility == GroupVisibility.public
                              ? Icons.public_rounded
                              : Icons.lock_outline_rounded,
                          context.t('social_chat.visibility_label'),
                          _visibilityLabel(context, _group.visibility),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: statTile(
                          Icons.door_front_door_outlined,
                          context.t('social_chat.join_policy_label'),
                          _joinPolicyLabel(context, _group.joinPolicy),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AppButton(
                    label: context.t('social_chat.invite_friend_title'),
                    icon: Icons.person_add_outlined,
                    variant: AppButtonVariant.tonal,
                    fullWidth: true,
                    onPressed: _inviteFriendDialog,
                  ),
                  if (_group.canManageRoles) ...[
                    const SizedBox(height: 8),
                    AppButton(
                      label: context.t('social_chat.group_settings_title'),
                      icon: Icons.settings_outlined,
                      variant: AppButtonVariant.outlined,
                      fullWidth: true,
                      onPressed: _editGroupInfoDialog,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            PostCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: c.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.t('social_chat.group_rules_title'),
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...List.generate(
                    rulesList.length > 3 ? 3 : rulesList.length,
                    (i) => Padding(
                      padding: EdgeInsets.only(bottom: i == 2 ? 0 : 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: c.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              rulesList[i].replaceFirst(
                                RegExp(r'^\d+\.\s*'),
                                '',
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildNonMemberView(BuildContext context) {
    final c = context.colors;
    final rulesList = _parseRules(_group.rules);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: Text(_group.name, style: context.text.titleLarge),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildGroupHeroCard(),
                if (_group.rules.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  PostCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: c.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.t('social_chat.group_rules_title'),
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...List.generate(
                          rulesList.length,
                          (i) => _buildRuleRow(context, i, rulesList[i]),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (_group.joinPolicy == GroupJoinPolicy.inviteOnly)
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.mail_outline_rounded, color: c.warning),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.t('social_chat.join_invite_only_hint'),
                            style: context.text.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  AppButton(
                    label: _group.joinPolicy == GroupJoinPolicy.open
                        ? context.t('social_chat.join_group_btn')
                        : context.t('social_chat.request_to_join_btn'),
                    icon: Icons.group_add_rounded,
                    fullWidth: true,
                    onPressed: _joinOrRequest,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRuleRow(BuildContext context, int idx, String rawRule) {
    final c = context.colors;
    final clean = rawRule.replaceFirst(RegExp(r'^\d+\.\s*'), '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${idx + 1}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: c.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              clean,
              style: context.text.bodyMedium?.copyWith(
                color: c.textPrimary,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_group.isMember) {
      return _buildNonMemberView(context);
    }

    final c = context.colors;
    final isDesktop = context.isDesktop;
    final showSidePanel = MediaQuery.of(context).size.width >= 1120;
    final membersCount =
        _members.isNotEmpty ? _members.length : _group.membersCount;

    final groupUnread = context.watch<SocialUnreadService>().unreadForGroup(
      _group.id,
    );
    final tabLabels = [
      context.t('social_chat.tab_posts'),
      context.t('social_chat.tab_chat'),
      if (_isProject) context.t('social_chat.tab_project'),
      context.t('social_chat.tab_members_count', {
        'count': '${_members.length}',
      }),
      context.t('social_chat.tab_governance'),
    ];
    final tabBadges = [
      0,
      _tabIndex == 1 ? 0 : groupUnread,
      if (_isProject) 0,
      0,
      0,
    ];

    final mainColumn = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Center(
            child: AppTabBar(
              labels: tabLabels,
              badgeCounts: tabBadges,
              selectedIndex: _tabIndex,
              scrollable: true,
              onChanged: (idx) {
                setState(() => _tabIndex = idx);
                _tabController.animateTo(idx);
                _syncChatPresence();
              },
            ),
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
    );

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.background,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.divider),
        ),
        title: Row(
          children: [
            _buildGroupEmblem(size: 34),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _group.name,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${_categoryLabel(context, _group.category)} • ${_visibilityLabel(context, _group.visibility)} • ${context.t('social_chat.members_short', {'count': '$membersCount'})}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_group.isMember) ...[
            IconButton(
              tooltip: context.t('calls.audio_call'),
              icon: Icon(Icons.call_rounded, color: c.primary),
              onPressed: () => _startGroupCall(video: false),
            ),
            IconButton(
              tooltip: context.t('calls.video_call'),
              icon: Icon(Icons.videocam_rounded, color: c.primary),
              onPressed: () => _startGroupCall(video: true),
            ),
          ],
          if (_group.canManageRoles)
            IconButton(
              tooltip: context.t('social_chat.group_settings_title'),
              icon: Icon(Icons.settings_outlined, color: c.textPrimary),
              onPressed: _editGroupInfoDialog,
            ),
          IconButton(
            tooltip: context.t('social_chat.invite_friend_title'),
            icon: Icon(Icons.person_add_outlined, color: c.textPrimary),
            onPressed: _inviteFriendDialog,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: isDesktop
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: mainColumn),
                    if (showSidePanel) _buildDesktopSidebar(),
                  ],
                ),
              ),
            )
          : mainColumn,
    );
  }

  Future<void> _sendChatText(String txt) async {
    if (txt.isEmpty) return;

    final reply = _replyTo;
    bool isOnline = true;
    try {
      isOnline = Provider.of<ConnectivityService>(
        context,
        listen: false,
      ).hasConnection;
    } catch (_) {
      isOnline = true;
    }

    if (!isOnline) {
      _chatCtrl.clear();
      setState(() => _replyTo = null);
      await OfflineMessageQueueService.instance.enqueueGroupMessage(
        groupId: _group.id,
        body: txt,
        replyToId: reply?.id,
      );
      if (mounted) {
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('social_chat.queued_offline_snack'),
        );
      }
      _scrollChatToBottom();
      return;
    }

    final myUid = AuthService.currentUser?.id ?? '';
    final myName =
        (AuthService.currentUser?.userMetadata?['username'] as String?) ??
        context.tRead('social_chat.me');
    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final optimistic = GroupChatMessage(
      id: tempId,
      groupId: _group.id,
      senderId: myUid,
      senderName: myName,
      body: txt,
      replyToId: reply?.id,
      createdAt: DateTime.now(),
    );

    _chatCtrl.clear();
    setState(() {
      _pendingGroupMsgIds.add(tempId);
      _messages.add(optimistic);
      _replyTo = null;
    });
    ChatSoundService.instance.playSent();

    try {
      await SocialGroupsService.sendGroupMessage(
        groupId: _group.id,
        body: txt,
        replyToId: reply?.id,
      );
      if (mounted) {
        _pendingGroupMsgIds.remove(tempId);
        await _reloadChatOnly();
      }
    } catch (e) {
      if (mounted) {
        if (isNetworkError(e)) {
          setState(() {
            _pendingGroupMsgIds.remove(tempId);
            _messages.removeWhere((m) => m.id == tempId);
          });
          await OfflineMessageQueueService.instance.enqueueGroupMessage(
            groupId: _group.id,
            body: txt,
            replyToId: reply?.id,
          );
          if (mounted) {
            showOfflineRequiredSnackBar(
              context,
              message: context.tRead('social_chat.queued_offline_snack'),
            );
          }
          _scrollChatToBottom();
          return;
        }
        setState(() {
          _pendingGroupMsgIds.remove(tempId);
          _messages.removeWhere((m) => m.id == tempId);
          if (_chatCtrl.text.isEmpty) {
            _chatCtrl.text = txt;
          }
        });
        showUserErrorSnackBar(context, e);
      }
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

    final label = switch (messageType) {
      'image' => '📷 Image',
      'voice' => '🎤 ${AppL10n.tr('social_chat.media_voice')}',
      'audio' => '🎵 $fileName',
      _ => '📄 $fileName',
    };

    Future<void> queueMediaOffline() async {
      final localPath = await MediaOfflineCacheService.instance.saveBytes(
        'offline_group_${DateTime.now().microsecondsSinceEpoch}',
        bytes,
        fileName: fileName,
      );
      await OfflineMessageQueueService.instance.enqueueGroupMessage(
        groupId: _group.id,
        body: label,
        messageType: messageType,
        localMediaPath: localPath,
        mediaName: fileName,
        contentType: contentType,
        mediaDurationMs: durationMs,
        replyToId: _replyTo?.id,
      );
      if (mounted) {
        setState(() {
          _replyTo = null;
          _sendingChat = false;
        });
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('social_chat.queued_offline_snack'),
        );
      }
      _scrollChatToBottom();
    }

    bool isOnline = true;
    try {
      isOnline = Provider.of<ConnectivityService>(
        context,
        listen: false,
      ).hasConnection;
    } catch (_) {
      isOnline = true;
    }

    if (!isOnline) {
      await queueMediaOffline();
      return;
    }

    setState(() => _sendingChat = true);
    try {
      final url = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: fileName,
        folder: 'groups/${_group.id}',
        contentType: contentType,
      );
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
      ChatSoundService.instance.playSent();
      await _reloadChatOnly();
    } catch (e) {
      if (mounted) {
        if (isNetworkError(e)) {
          await queueMediaOffline();
          return;
        }
        showUserErrorSnackBar(context, e);
      }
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
      isSending: _pendingGroupMsgIds.contains(m.id),
      reactions: m.reactions,
      createdAt: m.createdAt,
    );
  }

  Widget _buildChatTab() {
    final myUid = AuthService.currentUser?.id ?? '';
    final pendingQueue =
        OfflineMessageQueueService.instance.pendingForGroup(_group.id);
    final totalCount = _messages.length + pendingQueue.length;

    final activeCall = CallService.instance.activeCallForGroup(_group.id);

    return Column(
      children: [
        if (activeCall != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  activeCall.isVideo
                      ? Icons.videocam_rounded
                      : Icons.call_rounded,
                  color: const Color(0xFF10B981),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    activeCall.isVideo
                        ? context.t('calls.group_video_active')
                        : context.t('calls.group_audio_active'),
                    style: context.text.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.colors.textPrimary,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _startGroupCall(video: activeCall.isVideo),
                  child: Text(context.t('calls.join')),
                ),
              ],
            ),
          ),
        Expanded(
          child: (_messages.isEmpty && pendingQueue.isEmpty)
              ? AppEmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: context.t('social_chat.tab_chat'),
                  subtitle: context.t('social_chat.group_chat_empty'),
                )
              : ListView.builder(
                  controller: _chatScrollCtrl,
                  padding: const EdgeInsets.all(14),
                  itemCount: totalCount,
                  itemBuilder: (_, idx) {
                    if (idx >= _messages.length) {
                      final q = pendingQueue[idx - _messages.length];
                      final model = ChatMessageModel(
                        id: q.id,
                        senderId: myUid,
                        senderName: context.t('social_chat.me'),
                        body: q.body,
                        messageType: q.messageType,
                        mediaUrl: q.localMediaPath,
                        mediaName: q.mediaName,
                        mediaDurationMs: q.mediaDurationMs,
                        replyToId: q.replyToId,
                        isDelivered: false,
                        isRead: false,
                        isSending: true,
                        isQueuedOffline: true,
                        createdAt: q.createdOfflineAt,
                      );
                      return ChatMessageBubble(
                        message: model,
                        myUid: myUid,
                        showSenderName: true,
                        onReply: () {},
                        onToggleReaction: (_) {},
                      );
                    }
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
                          onReply: () => _startReply(model),
                          onToggleReaction: (emoji) =>
                              _toggleGroupReaction(m, emoji),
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
            focusNode: _composerFocusNode,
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
    final c = context.colors;
    final myName =
        (AuthService.currentUser?.userMetadata?['username'] as String?) ?? 'N';
    final canPost = _group.myStatus != 'muted';

    final composerCard = canPost
        ? PostCard(
            onTap: _openGroupPostComposer,
            child: Row(
              children: [
                UserAvatar(
                  name: myName,
                  avatarUrl: AuthService.cachedAvatarUrl,
                  radius: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: c.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      context.t('social_chat.group_composer_hint', {
                        'name': _group.name,
                      }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontSize: 13,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.edit_rounded, size: 18, color: c.primary),
              ],
            ),
          )
        : null;

    return Stack(
      children: [
        RefreshIndicator(
          color: c.primary,
          onRefresh: () => _load(forceRefresh: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
            children: [
              if (composerCard != null) ...[
                composerCard,
                const SizedBox(height: 14),
              ],
              if (_posts.isEmpty)
                PostCard(
                  child: AppEmptyState(
                    icon: Icons.forum_outlined,
                    title: context.t('social_chat.group_posts_empty_title'),
                    subtitle: context.t('social_chat.group_posts_empty'),
                    actionLabel: canPost ? context.t('common.publish') : null,
                    onAction: canPost ? _openGroupPostComposer : null,
                  ),
                )
              else
                ...List.generate(
                  _posts.length,
                  (idx) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: SocialPostCard(
                      post: _posts[idx],
                      onPostRemoved: () => _load(forceRefresh: true),
                      onAuthorBlocked: (_) => _load(forceRefresh: true),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (canPost && _posts.isNotEmpty && !context.isDesktop)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              onPressed: _openGroupPostComposer,
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: Text(
                context.t('common.publish'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _editGroupInfoDialog() async {
    if (!requireOnline(context)) return;
    final saved = await GroupFormDialog.show(context, existing: _group);
    if (saved == true) {
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.group_info_saved'),
        );
      }
      _load(forceRefresh: true);
    }
  }

  Future<void> _toggleTaskWithNote(GroupTask t, bool markDone) async {
    if (!requireOnline(context)) return;
    if (!markDone) {
      await SocialGroupsService.updateGroupTaskStatus(
        taskId: t.id,
        status: 'todo',
        completionNote: '',
      );
      _load(forceRefresh: true);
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
      _load(forceRefresh: true);
    }
  }

  Future<void> _addTaskDialog() async {
    if (!requireOnline(context)) return;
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
    if (ok == true) _load(forceRefresh: true);
  }

  Future<void> _uploadProjectFile() async {
    if (!requireOnline(context)) return;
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
      _load(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Widget _buildProjectTab() {
    final c = context.colors;
    final doneCount = _tasks.where((t) => t.status == 'done').length;
    final progress = _tasks.isEmpty ? 0.0 : doneCount / _tasks.length;
    final pct = (progress * 100).round();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        PostCard(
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
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Icon(
                      Icons.rocket_launch_outlined,
                      size: 18,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('social_chat.project_progress', {
                        'done': '$doneCount',
                        'total': '${_tasks.length}',
                      }),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  AppBadge(
                    label: '$pct%',
                    tone: pct == 100
                        ? AppSemanticTone.success
                        : AppSemanticTone.primary,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: c.subtleSurface,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    pct == 100 ? c.success : c.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.t('social_chat.collab_tasks_title'),
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            AppButton(
              label: context.t('social_chat.add_btn'),
              icon: Icons.add_task_rounded,
              variant: AppButtonVariant.tonal,
              onPressed: _addTaskDialog,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_tasks.isEmpty)
          PostCard(
            child: AppEmptyState(
              icon: Icons.task_alt_rounded,
              title: context.t('social_chat.collab_tasks_title'),
              subtitle: context.t('social_chat.no_project_tasks'),
            ),
          )
        else
          ..._tasks.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  leading: Checkbox(
                    value: t.status == 'done',
                    onChanged: (v) => _toggleTaskWithNote(t, v == true),
                  ),
                  title: Text(
                    t.title,
                    style: context.text.titleSmall?.copyWith(
                      decoration: t.status == 'done'
                          ? TextDecoration.lineThrough
                          : null,
                      color: t.status == 'done'
                          ? c.textSecondary
                          : c.textPrimary,
                    ),
                  ),
                  subtitle: (t.assignedToName != null ||
                          t.completionNote.isNotEmpty)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (t.assignedToName != null)
                              Text(
                                context.t('social_chat.assigned_to', {
                                  'name': t.assignedToName!,
                                }),
                                style: context.text.bodySmall,
                              ),
                            if (t.completionNote.isNotEmpty)
                              Text(
                                context.t('social_chat.note_prefix', {
                                  'note': t.completionNote,
                                }),
                                style: context.text.bodySmall?.copyWith(
                                  fontStyle: FontStyle.italic,
                                  color: c.success,
                                ),
                              ),
                          ],
                        )
                      : null,
                ),
              ),
            ),
          ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.t('social_chat.resources_title'),
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            AppButton(
              label: context.t('social_chat.share_file_btn'),
              icon: Icons.upload_file_rounded,
              variant: AppButtonVariant.tonal,
              onPressed: _uploadProjectFile,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_resources.isEmpty)
          PostCard(
            child: AppEmptyState(
              icon: Icons.folder_open_rounded,
              title: context.t('social_chat.resources_title'),
              subtitle: context.t('social_chat.no_shared_files'),
            ),
          )
        else
          ..._resources.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                      ),
                      child: Icon(
                        Icons.insert_drive_file_outlined,
                        color: c.primary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                          Text(
                            context.t('social_chat.shared_by', {
                              'name': r.uploaderName,
                            }),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.download_rounded, color: c.primary),
                      onPressed: () async {
                        if (r.filePath != null) {
                          final resKey = 'group_res:${r.filePath}';
                          final lowerTitle = r.title.toLowerCase();
                          final lowerPath = r.filePath!.toLowerCase();
                          final isPdf =
                              lowerTitle.endsWith('.pdf') ||
                              lowerPath.endsWith('.pdf');
                          final isImage =
                              lowerTitle.endsWith('.png') ||
                              lowerTitle.endsWith('.jpg') ||
                              lowerTitle.endsWith('.jpeg') ||
                              lowerTitle.endsWith('.webp') ||
                              lowerPath.endsWith('.png') ||
                              lowerPath.endsWith('.jpg') ||
                              lowerPath.endsWith('.jpeg') ||
                              lowerPath.endsWith('.webp');

                          if (isPdf) {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InAppPdfViewerPage(
                                  url: '',
                                  title: r.title,
                                  cacheKey: resKey,
                                  resolveUrl: () => SocialGroupsService
                                      .getGroupResourceSignedUrl(r.filePath!),
                                ),
                              ),
                            );
                            return;
                          }

                          if (!kIsWeb) {
                            String? localPath = await MediaOfflineCacheService
                                .instance
                                .getExistingLocalPath(
                                  resKey,
                                  fileName: r.title,
                                );
                            if (localPath == null) {
                              if (!mounted) return;
                              if (!requireOnline(context)) return;
                              final signedUrl = await SocialGroupsService
                                  .getGroupResourceSignedUrl(r.filePath!);
                              localPath = await MediaOfflineCacheService
                                  .instance
                                  .getOrDownload(
                                    signedUrl,
                                    cacheKey: resKey,
                                    fileName: r.title,
                                  );
                            }
                            if (localPath == null) {
                              if (mounted) {
                                showOfflineRequiredSnackBar(
                                  context,
                                  message: context.tRead(
                                    'social_chat.media_offline_unavailable',
                                  ),
                                );
                              }
                              return;
                            }
                            if (isImage) {
                              if (!mounted) return;
                              FullScreenImageViewer.show(
                                context,
                                imageProvider: FileImage(File(localPath)),
                              );
                              return;
                            }
                            if (Platform.isWindows ||
                                Platform.isLinux ||
                                Platform.isMacOS) {
                              await launchUrl(
                                Uri.file(localPath),
                                mode: LaunchMode.externalApplication,
                              );
                            } else {
                              await Share.shareXFiles(
                                [XFile(localPath)],
                                text: r.title,
                              );
                            }
                            return;
                          }

                          if (!context.mounted) return;
                          if (!requireOnline(context)) return;
                          final url = await SocialGroupsService
                              .getGroupResourceSignedUrl(r.filePath!);
                          await launchUrl(
                            Uri.parse(url),
                            mode: LaunchMode.externalApplication,
                          );
                        } else if (r.externalUrl != null) {
                          if (!requireOnline(context)) return;
                          await launchUrl(
                            Uri.parse(r.externalUrl!),
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMembersTab() {
    final c = context.colors;
    final myUid = AuthService.currentUser?.id;
    final priorityAvatarIds = SocialGroupsService.computePriorityAvatarIds(
      _members,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (_group.canModerate && _joinRequests.isNotEmpty) ...[
          Row(
            children: [
              Text(
                context.t('social_chat.pending_join_requests'),
                style: context.text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: '${_joinRequests.length}',
                tone: AppSemanticTone.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._joinRequests.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    UserAvatar(name: r.username, radius: 19),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.username, style: context.text.titleSmall),
                          if (r.message.isNotEmpty)
                            Text(
                              r.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: c.error.withValues(alpha: 0.14),
                        foregroundColor: c.error,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () async {
                        if (!requireOnline(context)) return;
                        await SocialGroupsService.reviewJoinRequest(
                          requestId: r.id,
                          approve: false,
                        );
                        _load(forceRefresh: true);
                      },
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: c.success.withValues(alpha: 0.14),
                        foregroundColor: c.success,
                      ),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      onPressed: () async {
                        if (!requireOnline(context)) return;
                        await SocialGroupsService.reviewJoinRequest(
                          requestId: r.id,
                          approve: true,
                        );
                        _load(forceRefresh: true);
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
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PublicProfilePage(
                    userId: m.userId,
                    initialName: m.username,
                  ),
                ),
              ),
              child: Row(
                children: [
                  UserAvatar(
                    name: m.username,
                    avatarUrl: m.avatarUrl,
                    radius: 21,
                    persistToDisk: priorityAvatarIds.contains(m.userId),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            AppBadge(
                              label: _memberRoleLabel(context, m.role),
                              icon: m.role == 'owner'
                                  ? Icons.workspace_premium_outlined
                                  : m.role == 'admin' || m.role == 'moderator'
                                  ? Icons.shield_outlined
                                  : null,
                              tone: _memberRoleTone(m.role),
                            ),
                            if (m.status == 'muted')
                              AppBadge(
                                label: context
                                    .t('social_chat.muted_suffix')
                                    .replaceAll(RegExp(r'[•·()\s]+'), ' ')
                                    .trim(),
                                icon: Icons.volume_off_rounded,
                                tone: AppSemanticTone.warning,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!isMe && _group.canModerate && m.role != 'owner')
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: c.textSecondary,
                      ),
                      onSelected: (action) async {
                        if (!requireOnline(context)) return;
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
                        _load(forceRefresh: true);
                      },
                      itemBuilder: (menuCtx) => [
                        if (_group.isOwner)
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'transfer',
                            icon: Icons.swap_horiz_rounded,
                            label: menuCtx.tRead(
                              'social_chat.action_transfer_owner',
                            ),
                            color: menuCtx.colors.questionBadge,
                          ),
                        if (_group.canManageRoles) ...[
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'role_admin',
                            icon: Icons.admin_panel_settings_outlined,
                            label: menuCtx.tRead('social_chat.action_make_admin'),
                            color: menuCtx.colors.info,
                          ),
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'role_mod',
                            icon: Icons.shield_outlined,
                            label: menuCtx.tRead('social_chat.action_make_mod'),
                            color: menuCtx.colors.success,
                          ),
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'role_member',
                            icon: Icons.person_outline_rounded,
                            label: menuCtx.tRead('social_chat.action_make_member'),
                          ),
                        ],
                        appPopupDivider(menuCtx),
                        appPopupMenuItem(
                          context: menuCtx,
                          value: 'warn',
                          icon: Icons.warning_amber_rounded,
                          label: menuCtx.tRead('social_chat.action_warn'),
                          color: menuCtx.colors.warning,
                        ),
                        if (m.status != 'muted')
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'mute',
                            icon: Icons.volume_off_rounded,
                            label: menuCtx.tRead('social_chat.action_mute_24h'),
                            color: menuCtx.colors.warning,
                          )
                        else
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'unmute',
                            icon: Icons.volume_up_rounded,
                            label: menuCtx.tRead('social_chat.action_unmute'),
                            color: menuCtx.colors.success,
                          ),
                        appPopupDivider(menuCtx),
                        appPopupMenuItem(
                          context: menuCtx,
                          value: 'ban',
                          icon: Icons.block_rounded,
                          label: menuCtx.tRead('social_chat.action_ban'),
                          destructive: true,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildGovernanceTab() {
    final c = context.colors;
    final rulesList = _parseRules(_group.rules);
    final showSidePanel = MediaQuery.of(context).size.width >= 1120;
    final ownerInactive =
        DateTime.now().difference(_group.ownerLastActiveAt).inDays >= 30;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
      children: [
        // ── 1. Carte Charte & Règles ──────────────────────────────────────
        PostCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Icon(
                      Icons.shield_outlined,
                      size: 20,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('social_chat.group_rules_title'),
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_group.canManageRoles)
                    IconButton(
                      tooltip: context.t('social_chat.edit_group_info_btn'),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 19,
                        color: c.primary,
                      ),
                      onPressed: _editGroupInfoDialog,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              ...List.generate(
                rulesList.length,
                (i) => _buildRuleRow(context, i, rulesList[i]),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── 2. Carte Gestion & Accès ──────────────────────────────────────
        PostCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.info.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: c.info,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('social_chat.group_governance_manage_title'),
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (!showSidePanel && _group.description.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  _group.description.trim(),
                  style: context.text.bodyMedium?.copyWith(
                    color: c.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  AppBadge(
                    label: _visibilityLabel(context, _group.visibility),
                    icon: _group.visibility == GroupVisibility.public
                        ? Icons.public_rounded
                        : Icons.lock_outline_rounded,
                    tone: _group.visibility == GroupVisibility.public
                        ? AppSemanticTone.info
                        : AppSemanticTone.warning,
                  ),
                  AppBadge(
                    label: _joinPolicyLabel(context, _group.joinPolicy),
                    icon: Icons.door_front_door_outlined,
                    tone: AppSemanticTone.neutral,
                  ),
                  if (_group.myRole != null)
                    AppBadge(
                      label: _memberRoleLabel(context, _group.myRole!),
                      icon: Icons.badge_outlined,
                      tone: _memberRoleTone(_group.myRole!),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_group.canManageRoles) ...[
                AppButton(
                  label: context.t('social_chat.edit_group_info_btn'),
                  icon: Icons.edit_outlined,
                  fullWidth: true,
                  onPressed: _editGroupInfoDialog,
                ),
                const SizedBox(height: 10),
              ],
              AppButton(
                label: context.t('social_chat.invite_friend_title'),
                icon: Icons.person_add_outlined,
                variant: AppButtonVariant.tonal,
                fullWidth: true,
                onPressed: _inviteFriendDialog,
              ),
              if (ownerInactive &&
                  (_group.myRole == 'admin' ||
                      _group.myRole == 'moderator')) ...[
                const SizedBox(height: 10),
                AppButton(
                  label: context.t('social_chat.claim_ownership_btn'),
                  icon: Icons.admin_panel_settings_rounded,
                  color: c.warning,
                  fullWidth: true,
                  onPressed: () async {
                    if (!requireOnline(context)) return;
                    await SocialGroupsService.claimInactiveOwnership(_group.id);
                    _load(forceRefresh: true);
                  },
                ),
              ],
              if (!_group.isOwner) ...[
                const SizedBox(height: 10),
                AppButton(
                  label: context.t('social_chat.leave_group_btn'),
                  icon: Icons.exit_to_app_rounded,
                  variant: AppButtonVariant.outlined,
                  color: c.error,
                  fullWidth: true,
                  onPressed: () async {
                    if (!requireOnline(context)) return;
                    await SocialGroupsService.leaveGroup(_group.id);
                    if (mounted) Navigator.pop(context);
                  },
                ),
              ],
            ],
          ),
        ),

        // ── 3. Carte Journal de modération (timeline) ─────────────────────
        if (_group.canModerate) ...[
          const SizedBox(height: 14),
          PostCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border),
                      ),
                      child: Icon(
                        Icons.history_rounded,
                        size: 20,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.t('social_chat.moderation_log_title'),
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    AppBadge(
                      label: '${_auditLogs.length}',
                      tone: AppSemanticTone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_auditLogs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: c.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.t('social_chat.no_audit_logs'),
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...List.generate(_auditLogs.length, (i) {
                    final log = _auditLogs[i];
                    final meta = _auditMeta(context, log.action);
                    final isLast = i == _auditLogs.length - 1;
                    return Padding(
                      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: meta.color.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              meta.icon,
                              size: 17,
                              color: meta.color,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        meta.label,
                                        style: context.text.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatShortDate(log.createdAt),
                                      style: context.text.bodySmall?.copyWith(
                                        fontSize: 11,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${log.actorName}'
                                  '${log.targetName != null ? ' → ${log.targetName}' : ''}',
                                  style: context.text.bodySmall?.copyWith(
                                    color: c.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (log.details.trim().isNotEmpty &&
                                    log.details.trim().toLowerCase() !=
                                        meta.label.toLowerCase()) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    log.details.trim(),
                                    style: context.text.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
