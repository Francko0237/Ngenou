import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/chat_media_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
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

  bool _loading = true;
  bool _sending = false;
  bool _actingFriend = false;
  bool _promptDismissed = false;

  List<DirectMessage> _messages = [];
  ChatMessageModel? _replyTo;
  FriendshipStatus _friendStatus = FriendshipStatus.none;
  String? _friendshipId;
  RealtimeChannel? _channel;

  String get _myUid => AuthService.currentUser?.id ?? '';
  String get _dismissKey =>
      'ngenou_dm_friend_prompt_seen_${_myUid}_${widget.otherUser.id}';

  @override
  void initState() {
    super.initState();
    _load();
    _channel = DirectMessagesService.subscribeToConversation(
      widget.otherUser.id,
      _reloadSilent,
    );
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _reloadSilent() async {
    try {
      final msgs = await DirectMessagesService.fetchConversation(
        widget.otherUser.id,
      );
      if (mounted) {
        setState(() => _messages = msgs);
        _scrollToBottom();
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() => _loading = true);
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
        showUserErrorSnackBar(context, e);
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
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final res = await DirectMessagesService.sendMessage(
        recipientId: widget.otherUser.id,
        body: text,
        replyToId: _replyTo?.id,
      );
      _msgCtrl.clear();
      if (!mounted) return;
      setState(() {
        if (!_messages.any((m) => m.id == res.message.id)) {
          _messages.add(res.message);
        }
        _replyTo = null;
        if (res.invitationSent) _friendStatus = FriendshipStatus.pendingSent;
        _sending = false;
      });
      _scrollToBottom();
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
        setState(() => _sending = false);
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
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final url = await ChatMediaService.uploadMedia(
        bytes: bytes,
        fileName: fileName,
        folder: 'dm',
        contentType: contentType,
      );
      final label = switch (messageType) {
        'image' => '📷 Image',
        'voice' => '🎤 ${AppL10n.tr('social_chat.media_voice')}',
        'audio' => '🎵 $fileName',
        _ => '📄 $fileName',
      };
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
        _sending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final u = widget.otherUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final showIncomingFriendPrompt =
        !_loading &&
        _friendStatus == FriendshipStatus.pendingReceived &&
        !_promptDismissed &&
        _messages.any((m) => m.senderId == u.id);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        titleSpacing: 0,
        title: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PublicProfilePage(userId: u.id, initialName: u.username),
            ),
          ).then((_) => _load()),
          child: Row(
            children: [
              UserAvatar(name: u.username, avatarUrl: u.avatarUrl, radius: 18),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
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
                    _friendshipChip(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Bandeau invitation amitié ──────────────────────────────────
          if (showIncomingFriendPrompt)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(
                AppSpacing.sm + 4,
                AppSpacing.sm + 2,
                AppSpacing.sm + 4,
                AppSpacing.xs,
              ),
              padding: const EdgeInsets.all(AppSpacing.cardPadding - 4),
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: isDark ? 0.16 : 0.08),
                borderRadius: BorderRadius.circular(AppRadius.button),
                border: Border.all(color: c.primary.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.person_add_rounded,
                        color: c.primary,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          context.t('social_chat.dm_incoming_banner_title', {
                            'name': u.username,
                          }),
                          style: context.text.titleSmall?.copyWith(
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.t('common.close'),
                        visualDensity: VisualDensity.compact,
                        onPressed: _dismissPrompt,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    context.t('social_chat.dm_incoming_banner_sub'),
                    style: context.text.bodySmall,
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
                        label: Text(
                          context.t('social_chat.dm_accept_friendship'),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _actingFriend ? null : _declineFriend,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.error,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: Text(
                          context.t('social_chat.dm_decline_friendship'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // ── Fil de messages ────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 46,
                            color: c.primary.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: AppSpacing.sm + 4),
                          Text(
                            context.t('social_chat.dm_empty_title', {
                              'name': u.username,
                            }),
                            textAlign: TextAlign.center,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 15.5,
                            ),
                          ),
                          if (_friendStatus == FriendshipStatus.none) ...[
                            const SizedBox(height: AppSpacing.xs + 2),
                            Text(
                              context.t('social_chat.dm_empty_invite_hint'),
                              textAlign: TextAlign.center,
                              style: context.text.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm + 6,
                      vertical: AppSpacing.sm + 4,
                    ),
                    itemCount: _messages.length,
                    itemBuilder: (_, idx) {
                      final m = _messages[idx];
                      final showDate =
                          idx == 0 ||
                          !isSameChatDay(
                            _messages[idx - 1].createdAt,
                            m.createdAt,
                          );
                      final model = _toChatModel(m);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showDate) ChatDateDivider(date: m.createdAt),
                          ChatMessageBubble(
                            message: model,
                            myUid: _myUid,
                            onReply: () => setState(() => _replyTo = model),
                            onToggleReaction: (emoji) async {
                              await DirectMessagesService.toggleReaction(
                                messageId: m.id,
                                emoji: emoji,
                              );
                              _reloadSilent();
                            },
                          ),
                        ],
                      );
                    },
                  ),
          ),

          // ── Barre de composition ───────────────────────────────────────
          ChatComposerBar(
            controller: _msgCtrl,
            hintText: context.t('social_chat.dm_composer_hint', {
              'name': u.username,
            }),
            sending: _sending,
            replyTo: _replyTo,
            onCancelReply: () => setState(() => _replyTo = null),
            onSendText: _sendText,
            onSendMedia: _sendMedia,
          ),
        ],
      ),
    );
  }
}
