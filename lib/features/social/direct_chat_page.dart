import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/call_service.dart';
import '../../core/services/chat_media_service.dart';
import '../../core/services/chat_sound_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/media_offline_cache_service.dart';
import '../../core/services/offline_message_queue_service.dart';
import '../../core/services/presence_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/social_unread_service.dart';
import '../../core/utils/error_formatter.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_popup_menu.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'call_screen_page.dart';
import 'public_profile_page.dart';
import 'widgets/rich_chat_widgets.dart';

class DirectChatPage extends StatefulWidget {
  final PublicProfile otherUser;
  const DirectChatPage({super.key, required this.otherUser});

  @override
  State<DirectChatPage> createState() => _DirectChatPageState();
}

class _DirectChatPageState extends State<DirectChatPage> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _composerFocusNode = FocusNode();

  bool _loading = true;
  bool _uploadingMedia = false;
  bool _actingFriend = false;
  bool _promptDismissed = false;
  bool _showScrollDown = false;

  final Set<String> _pendingTempIds = {};
  List<DirectMessage> _messages = [];
  ChatMessageModel? _replyTo;
  FriendshipStatus _friendStatus = FriendshipStatus.none;
  String? _friendshipId;
  RealtimeChannel? _channel;

  String get _myUid => AuthService.currentUser?.id ?? '';
  String get _dismissKey =>
      'ngenou_dm_friend_prompt_seen_${_myUid}_${widget.otherUser.id}';

  int _lastQueueSentRev = 0;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScrollChanged);
    ChatSoundService.instance.enterConversation('dm_${widget.otherUser.id}');
    SocialUnreadService.instance.markDmRead(widget.otherUser.id);
    _lastQueueSentRev = OfflineMessageQueueService.instance.sentRevision;
    OfflineMessageQueueService.instance.addListener(_onOfflineQueueChanged);
    OfflineMessageQueueService.instance.init();
    _load();
    _channel = DirectMessagesService.subscribeToConversation(
      widget.otherUser.id,
      _reloadSilent,
    );
  }

  void _onOfflineQueueChanged() {
    if (!mounted) return;
    final currentRev = OfflineMessageQueueService.instance.sentRevision;
    if (currentRev != _lastQueueSentRev) {
      _lastQueueSentRev = currentRev;
      _reloadSilent();
    } else {
      setState(() {});
    }
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients) return;
    final distance =
        _scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset;
    final shouldShow = distance > 260;
    if (shouldShow != _showScrollDown && mounted) {
      setState(() => _showScrollDown = shouldShow);
    }
  }

  @override
  void dispose() {
    OfflineMessageQueueService.instance.removeListener(_onOfflineQueueChanged);
    ChatSoundService.instance.leaveConversation('dm_${widget.otherUser.id}');
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _scrollCtrl.removeListener(_onScrollChanged);
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _composerFocusNode.dispose();
    super.dispose();
  }

  void _startReply(ChatMessageModel model) {
    setState(() => _replyTo = model);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composerFocusNode.requestFocus();
    });
  }

  Future<void> _toggleReaction(DirectMessage m, String emoji) async {
    if (m.id.startsWith('temp_') || _myUid.isEmpty) return;
    if (!requireOnline(context)) return;
    final previous = List<DirectMessage>.from(_messages);
    final nextReactions = applySingleUserReaction(m.reactions, _myUid, emoji);
    setState(() {
      _messages = _messages
          .map((item) => item.id == m.id ? item.copyWith(reactions: nextReactions) : item)
          .toList();
    });
    try {
      await DirectMessagesService.toggleReaction(
        messageId: m.id,
        emoji: emoji,
      );
      _reloadSilent();
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages = previous);
      showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _reloadSilent() async {
    try {
      final msgs = await DirectMessagesService.fetchConversation(
        widget.otherUser.id,
      );
      if (!mounted) return;

      final prevLastId = _messages.isNotEmpty ? _messages.last.id : null;
      final prevCount = _messages.length;
      final pendingMessages = _messages
          .where((m) => _pendingTempIds.contains(m.id))
          .toList();

      final merged = List<DirectMessage>.from(msgs);
      for (final temp in pendingMessages) {
        final alreadySaved = msgs.any(
          (m) =>
              m.senderId == temp.senderId &&
              m.body == temp.body &&
              m.createdAt.difference(temp.createdAt).inSeconds.abs() < 15,
        );
        if (!alreadySaved) {
          merged.add(temp);
        }
      }

      final newLastId = merged.isNotEmpty ? merged.last.id : null;
      final hasNewMessage = merged.length > prevCount || newLastId != prevLastId;
      final receivedNewFromOther =
          hasNewMessage &&
          merged.isNotEmpty &&
          merged.last.senderId != _myUid &&
          merged.last.id != prevLastId;

      setState(() => _messages = merged);
      if (receivedNewFromOther) {
        ChatSoundService.instance.playReceivedInChat();
        SocialUnreadService.instance.markDmRead(widget.otherUser.id);
      }
      if (hasNewMessage) {
        _scrollToBottom();
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    // 1. Affichage instantané des messages en cache local (mode hors-ligne)
    if (_messages.isEmpty) {
      final cachedMsgs = await DirectMessagesService.getCachedConversation(
        widget.otherUser.id,
      );
      if (cachedMsgs.isNotEmpty && mounted) {
        setState(() {
          _messages = cachedMsgs;
          _loading = false;
        });
        _scrollToBottom();
      }
    }
    if (_messages.isEmpty && mounted) {
      setState(() => _loading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final dismissed = prefs.getBool(_dismissKey) ?? false;
      final results = await Future.wait([
        DirectMessagesService.fetchConversation(widget.otherUser.id),
        SocialFriendsService.getFriendshipStatus(widget.otherUser.id),
      ]);
      if (!mounted) return;
      final msgs = results[0] as List<DirectMessage>;
      final fInfo =
          results[1] as ({FriendshipStatus status, String? friendshipId});
      SocialUnreadService.instance.markDmRead(widget.otherUser.id);
      setState(() {
        _messages = msgs;
        _friendStatus = fInfo.status;
        _friendshipId = fInfo.friendshipId;
        _promptDismissed = dismissed;
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        if (_messages.isEmpty) showUserErrorSnackBar(context, e);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: AppDurations.slow,
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _dismissPrompt() async {
    setState(() => _promptDismissed = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissKey, true);
  }

  Future<void> _acceptFriend() async {
    if (_friendshipId == null || _actingFriend) return;
    if (!requireOnline(context)) return;
    setState(() => _actingFriend = true);
    try {
      await SocialFriendsService.acceptRequest(_friendshipId!);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dismissKey, true);
      if (mounted) {
        setState(() {
          _friendStatus = FriendshipStatus.accepted;
          _promptDismissed = true;
          _actingFriend = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tRead('social_chat.dm_now_friends', {
                'name': widget.otherUser.username,
              }),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _actingFriend = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _declineFriend() async {
    if (_friendshipId == null || _actingFriend) return;
    if (!requireOnline(context)) return;
    setState(() => _actingFriend = true);
    try {
      await SocialFriendsService.declineRequest(_friendshipId!);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dismissKey, true);
      if (mounted) {
        setState(() {
          _friendStatus = FriendshipStatus.none;
          _friendshipId = null;
          _promptDismissed = true;
          _actingFriend = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _actingFriend = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _sendText(String text) async {
    if (text.isEmpty) return;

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
      _msgCtrl.clear();
      setState(() => _replyTo = null);
      await OfflineMessageQueueService.instance.enqueueDirectMessage(
        otherUserId: widget.otherUser.id,
        body: text,
        replyToId: reply?.id,
      );
      if (mounted) {
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('social_chat.queued_offline_snack'),
        );
      }
      _scrollToBottom();
      return;
    }

    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final optimistic = DirectMessage(
      id: tempId,
      senderId: _myUid,
      recipientId: widget.otherUser.id,
      body: text,
      replyToId: reply?.id,
      isRead: false,
      isDelivered: false,
      createdAt: DateTime.now(),
    );

    _msgCtrl.clear();
    setState(() {
      _pendingTempIds.add(tempId);
      _messages.add(optimistic);
      _replyTo = null;
    });
    _scrollToBottom();
    ChatSoundService.instance.playSent();

    try {
      final res = await DirectMessagesService.sendMessage(
        recipientId: widget.otherUser.id,
        body: text,
        replyToId: reply?.id,
      );
      if (!mounted) return;
      setState(() {
        _pendingTempIds.remove(tempId);
        final tempIdx = _messages.indexWhere((m) => m.id == tempId);
        final alreadyHasReal = _messages.any((m) => m.id == res.message.id);
        if (alreadyHasReal) {
          if (tempIdx != -1) _messages.removeAt(tempIdx);
        } else if (tempIdx != -1) {
          _messages[tempIdx] = res.message;
        } else {
          _messages.add(res.message);
        }
        if (res.invitationSent) _friendStatus = FriendshipStatus.pendingSent;
      });
      if (res.invitationSent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tRead('social_chat.dm_msg_and_invite_sent', {
                'name': widget.otherUser.username,
              }),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        if (isNetworkError(e)) {
          setState(() {
            _pendingTempIds.remove(tempId);
            _messages.removeWhere((m) => m.id == tempId);
          });
          await OfflineMessageQueueService.instance.enqueueDirectMessage(
            otherUserId: widget.otherUser.id,
            body: text,
            replyToId: reply?.id,
          );
          if (mounted) {
            showOfflineRequiredSnackBar(
              context,
              message: context.tRead('social_chat.queued_offline_snack'),
            );
          }
          _scrollToBottom();
          return;
        }
        setState(() {
          _pendingTempIds.remove(tempId);
          _messages.removeWhere((m) => m.id == tempId);
          if (_msgCtrl.text.isEmpty) {
            _msgCtrl.text = text;
          }
        });
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _sendMedia({
    required Uint8List bytes,
    required String fileName,
    required String messageType,
    String? contentType,
    int? durationMs,
  }) async {
    if (_uploadingMedia) return;

    final label = switch (messageType) {
      'image' => '📷 Image',
      'voice' => '🎤 ${AppL10n.tr('social_chat.media_voice')}',
      'audio' => '🎵 $fileName',
      _ => '📄 $fileName',
    };

    Future<void> queueMediaOffline() async {
      final localPath = await MediaOfflineCacheService.instance.saveBytes(
        'offline_dm_${DateTime.now().microsecondsSinceEpoch}',
        bytes,
        fileName: fileName,
      );
      await OfflineMessageQueueService.instance.enqueueDirectMessage(
        otherUserId: widget.otherUser.id,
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
          _uploadingMedia = false;
        });
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('social_chat.queued_offline_snack'),
        );
      }
      _scrollToBottom();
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

    setState(() => _uploadingMedia = true);
    try {
      final url = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: fileName,
        folder: 'dm',
        contentType: contentType,
      );
      final res = await DirectMessagesService.sendMessage(
        recipientId: widget.otherUser.id,
        body: label,
        messageType: messageType,
        mediaUrl: url,
        mediaName: fileName,
        mediaDurationMs: durationMs,
        replyToId: _replyTo?.id,
      );
      if (!mounted) return;
      setState(() {
        if (!_messages.any((m) => m.id == res.message.id)) {
          _messages.add(res.message);
        }
        _replyTo = null;
        if (res.invitationSent) _friendStatus = FriendshipStatus.pendingSent;
        _uploadingMedia = false;
      });
      ChatSoundService.instance.playSent();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        if (isNetworkError(e)) {
          await queueMediaOffline();
          return;
        }
        setState(() => _uploadingMedia = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  ChatMessageModel _toChatModel(DirectMessage m) {
    DirectMessage? parent;
    if (m.replyToId != null) {
      for (final item in _messages) {
        if (item.id == m.replyToId) {
          parent = item;
          break;
        }
      }
    }
    final meLabel = context.t('social_chat.me');
    return ChatMessageModel(
      id: m.id,
      senderId: m.senderId,
      senderName: m.senderId == _myUid ? meLabel : widget.otherUser.username,
      body: m.body,
      messageType: m.messageType,
      mediaUrl: m.mediaUrl,
      mediaName: m.mediaName,
      mediaDurationMs: m.mediaDurationMs,
      replyToId: m.replyToId,
      replyToSenderName: parent == null
          ? null
          : (parent.senderId == _myUid ? meLabel : widget.otherUser.username),
      replyToPreview: parent == null ? null : _previewOf(parent),
      isDelivered: m.isDelivered,
      isRead: m.isRead,
      isSending: _pendingTempIds.contains(m.id),
      reactions: m.reactions,
      createdAt: m.createdAt,
    );
  }

  String _previewOf(DirectMessage m) {
    return switch (m.messageType) {
      'image' => '📷 ${context.t('social_chat.media_image')}',
      'document' =>
        '📄 ${m.mediaName ?? context.t('social_chat.media_document_fallback')}',
      'audio' =>
        '🎵 ${m.mediaName ?? context.t('social_chat.media_audio_fallback')}',
      'voice' => '🎤 ${context.t('social_chat.media_voice')}',
      _ => m.body,
    };
  }

  /// Badge statut amitié dans l'AppBar
  Widget _friendshipChip() {
    final c = context.colors;
    final (tone, label) = switch (_friendStatus) {
      FriendshipStatus.accepted => (
        AppSemanticTone.success,
        context.t('community.friends_badge'),
      ),
      FriendshipStatus.pendingSent => (
        AppSemanticTone.warning,
        context.t('social_chat.friend_status_sent'),
      ),
      FriendshipStatus.pendingReceived => (
        AppSemanticTone.info,
        context.t('social_chat.friend_status_received'),
      ),
      FriendshipStatus.none => (
        AppSemanticTone.primary,
        context.t('social_chat.friend_status_none'),
      ),
    };
    final accent = switch (tone) {
      AppSemanticTone.success => c.success,
      AppSemanticTone.warning => c.warning,
      AppSemanticTone.info => c.info,
      _ => c.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: context.text.labelSmall?.copyWith(color: accent),
      ),
    );
  }

  void _openOtherProfile() {
    final u = widget.otherUser;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PublicProfilePage(userId: u.id, initialName: u.username),
      ),
    ).then((_) => _load());
  }

  int get _sharedFilesCount =>
      _messages.where((m) => m.messageType == 'image' || m.messageType == 'document').length;

  Widget _roleBadge() {
    final u = widget.otherUser;
    if (u.role == 'admin') {
      return AppBadge(
        label: context.t('social_chat.role_platform_admin'),
        icon: Icons.shield_rounded,
        tone: AppSemanticTone.warning,
      );
    }
    if (u.role == 'teacher') {
      return AppBadge(
        label: context.t('social_chat.role_verified_teacher'),
        icon: Icons.verified_rounded,
        tone: AppSemanticTone.info,
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildIncomingFriendBanner(bool isDark) {
    final c = context.colors;
    final u = widget.otherUser;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.sm + 4,
        AppSpacing.sm + 2,
        AppSpacing.sm + 4,
        AppSpacing.xs,
      ),
      padding: const EdgeInsets.all(AppSpacing.cardPadding - 4),
      decoration: BoxDecoration(
        color: isDark
            ? c.primaryContainer.withValues(alpha: 0.5)
            : c.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: c.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person_add_rounded,
                  color: c.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Text(
                  context.t('social_chat.dm_incoming_banner_title', {
                    'name': u.username,
                  }),
                  style: context.text.titleSmall?.copyWith(fontSize: 13.5),
                ),
              ),
              IconButton(
                tooltip: context.t('common.close'),
                visualDensity: VisualDensity.compact,
                onPressed: _dismissPrompt,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            context.t('social_chat.dm_incoming_banner_sub'),
            style: context.text.bodySmall?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.icon(
                onPressed: _actingFriend ? null : _acceptFriend,
                style: FilledButton.styleFrom(
                  backgroundColor: c.success,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: Text(context.t('social_chat.dm_accept_friendship')),
              ),
              OutlinedButton.icon(
                onPressed: _actingFriend ? null : _declineFriend,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.error,
                  side: BorderSide(color: c.error.withValues(alpha: 0.45)),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: Text(context.t('social_chat.dm_decline_friendship')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final c = context.colors;
    final u = widget.otherUser;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.primaryContainer,
                  border: Border.all(
                    color: c.primary.withValues(alpha: 0.22),
                    width: 1.5,
                  ),
                ),
                child: UserAvatar(
                  name: u.username,
                  avatarUrl: u.avatarUrl,
                  radius: 34,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      context.t('social_chat.dm_empty_title', {
                        'name': u.username,
                      }),
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (u.isVerified) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.verified_rounded, size: 16, color: c.info),
                  ],
                ],
              ),
              if (_friendStatus == FriendshipStatus.none) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  context.t('social_chat.dm_empty_invite_hint'),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(
                    color: c.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessagesArea({required bool isDesktop}) {
    final c = context.colors;
    final pendingQueue =
        OfflineMessageQueueService.instance.pendingForDm(widget.otherUser.id);
    if (_loading && _messages.isEmpty && pendingQueue.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_messages.isEmpty && pendingQueue.isEmpty) {
      return _buildEmptyState();
    }

    final totalCount = _messages.length + pendingQueue.length;
    final listView = ListView.builder(
      controller: _scrollCtrl,
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? AppSpacing.lg : AppSpacing.sm + 6,
        vertical: AppSpacing.md,
      ),
      itemCount: totalCount,
      itemBuilder: (_, idx) {
        if (idx >= _messages.length) {
          final q = pendingQueue[idx - _messages.length];
          final model = ChatMessageModel(
            id: q.id,
            senderId: _myUid,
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
            myUid: _myUid,
            onReply: () {},
            onToggleReaction: (_) {},
          );
        }
        final m = _messages[idx];
        final showDate =
            idx == 0 ||
            !isSameChatDay(_messages[idx - 1].createdAt, m.createdAt);
        final model = _toChatModel(m);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDate) ChatDateDivider(date: m.createdAt),
            ChatMessageBubble(
              message: model,
              myUid: _myUid,
              onReply: () => _startReply(model),
              onToggleReaction: (emoji) => _toggleReaction(m, emoji),
            ),
          ],
        );
      },
    );

    return Stack(
      children: [
        isDesktop ? Scrollbar(controller: _scrollCtrl, child: listView) : listView,
        if (_showScrollDown)
          Positioned(
            right: AppSpacing.md,
            bottom: AppSpacing.sm + 4,
            child: Tooltip(
              message: context.t('social_chat.dm_scroll_bottom'),
              child: Material(
                color: c.cardSurface,
                elevation: 3,
                shape: CircleBorder(side: BorderSide(color: c.border)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _scrollToBottom,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: c.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDesktopInfoPanel() {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final u = widget.otherUser;
    final roleWidget = _roleBadge();
    final hasBio = u.bio != null && u.bio!.trim().isNotEmpty;
    final interests = u.interests.take(6).toList();

    Widget statPill(IconData icon, String label) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 17, color: c.primary),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: context.text.labelSmall?.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: 292,
      child: Container(
        decoration: BoxDecoration(
          color: c.cardSurface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.border),
          boxShadow: isDark ? null : AppShadows.cardLight(),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.t('social_chat.dm_contact_info'),
                style: context.text.labelLarge?.copyWith(
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Center(
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _openOtherProfile,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.primary.withValues(alpha: 0.28),
                        width: 2,
                      ),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        UserAvatar(
                          name: u.username,
                          avatarUrl: u.avatarUrl,
                          radius: 36,
                        ),
                        if (context.watch<PresenceService>().isOnline(u.id))
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              width: 15,
                              height: 15,
                              decoration: BoxDecoration(
                                color: c.success,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: c.cardSurface,
                                  width: 2.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm + 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      u.username,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (u.isVerified) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(Icons.verified_rounded, size: 16, color: c.info),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _friendshipChip(),
                    if (u.role == 'admin' || u.role == 'teacher') roleWidget,
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  statPill(
                    Icons.forum_outlined,
                    context.t('social_chat.dm_messages_count', {
                      'count': '${_messages.length}',
                    }),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  statPill(
                    Icons.folder_outlined,
                    context.t('social_chat.dm_shared_files_count', {
                      'count': '$_sharedFilesCount',
                    }),
                  ),
                ],
              ),
              if (hasBio) ...[
                const SizedBox(height: AppSpacing.md),
                Divider(height: 1, color: c.divider),
                const SizedBox(height: AppSpacing.md),
                Text(
                  u.bio!.trim(),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
              if (interests.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  context.t('social_chat.dm_interests_label'),
                  style: context.text.labelSmall?.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: interests
                      .map(
                        (tag) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.subtleSurface,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            tag,
                            style: context.text.labelSmall?.copyWith(
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton.icon(
                onPressed: _openOtherProfile,
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: Text(context.t('social_chat.dm_view_profile')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final u = widget.otherUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = context.isDesktop;
    final isOtherOnline = context.watch<PresenceService>().isOnline(u.id);

    final showIncomingFriendPrompt =
        !_loading &&
        _friendStatus == FriendshipStatus.pendingReceived &&
        !_promptDismissed &&
        _messages.any((m) => m.senderId == u.id);

    final composer = ChatComposerBar(
      controller: _msgCtrl,
      focusNode: _composerFocusNode,
      hintText: context.t('social_chat.dm_composer_hint', {'name': u.username}),
      sending: _uploadingMedia,
      replyTo: _replyTo,
      onCancelReply: () => setState(() => _replyTo = null),
      onSendText: _sendText,
      onSendMedia: _sendMedia,
    );

    final appBar = AppBar(
      toolbarHeight: 64,
      backgroundColor: c.cardSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 0,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, color: c.divider),
      ),
      title: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        onTap: _openOtherProfile,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  UserAvatar(
                    name: u.username,
                    avatarUrl: u.avatarUrl,
                    radius: 19,
                  ),
                  if (isOtherOnline)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: c.success,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.cardSurface, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            u.username,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (u.isVerified) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Icon(Icons.verified_rounded, size: 14, color: c.info),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (isOtherOnline) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: c.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            context.t('social_chat.online_status'),
                            style: context.text.labelSmall?.copyWith(
                              color: c.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        _friendshipChip(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: context.t('calls.audio_call'),
          icon: Icon(Icons.call_rounded, color: c.primary),
          onPressed: () async {
            if (!requireOnline(context)) return;
            final ok = await CallService.instance.startDirectCall(
              otherUser: u,
              video: false,
            );
            if (!context.mounted) return;
            if (ok) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CallScreenPage()),
              );
            } else {
              showUserErrorSnackBar(
                context,
                CallService.instance.lastError ??
                    context.tRead('calls.call_failed'),
              );
            }
          },
        ),
        IconButton(
          tooltip: context.t('calls.video_call'),
          icon: Icon(Icons.videocam_rounded, color: c.primary),
          onPressed: () async {
            if (!requireOnline(context)) return;
            final ok = await CallService.instance.startDirectCall(
              otherUser: u,
              video: true,
            );
            if (!context.mounted) return;
            if (ok) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CallScreenPage()),
              );
            } else {
              showUserErrorSnackBar(
                context,
                CallService.instance.lastError ??
                    context.tRead('calls.call_failed'),
              );
            }
          },
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded, color: c.textSecondary),
          onSelected: (value) {
            if (value == 'profile') _openOtherProfile();
            if (value == 'refresh') _load();
          },
          itemBuilder: (menuCtx) => [
            appPopupMenuItem(
              context: menuCtx,
              value: 'profile',
              icon: Icons.person_outline_rounded,
              label: menuCtx.tRead('social_chat.dm_view_profile'),
            ),
            appPopupDivider(menuCtx),
            appPopupMenuItem(
              context: menuCtx,
              value: 'refresh',
              icon: Icons.refresh_rounded,
              label: menuCtx.tRead('social_chat.dm_refresh'),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );

    if (!isDesktop) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: appBar,
        body: Column(
          children: [
            if (showIncomingFriendPrompt) _buildIncomingFriendBanner(isDark),
            Expanded(child: _buildMessagesArea(isDesktop: false)),
            composer,
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: appBar,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showInfoPanel = constraints.maxWidth >= 1120;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.cardSurface,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          border: Border.all(color: c.border),
                          boxShadow: isDark ? null : AppShadows.cardLight(),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: Column(
                            children: [
                              if (showIncomingFriendPrompt)
                                _buildIncomingFriendBanner(isDark),
                              Expanded(
                                child: ColoredBox(
                                  color: c.background.withValues(
                                    alpha: isDark ? 0.55 : 0.65,
                                  ),
                                  child: _buildMessagesArea(isDesktop: true),
                                ),
                              ),
                              composer,
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (showInfoPanel) ...[
                      const SizedBox(width: AppSpacing.md),
                      _buildDesktopInfoPanel(),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
