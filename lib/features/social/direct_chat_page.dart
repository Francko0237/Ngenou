import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/chat_media_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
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
          duration: const Duration(milliseconds: 220),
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
              'Vous êtes maintenant ami(e) avec ${widget.otherUser.username} !',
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
        if (res.invitationSent) {
          _friendStatus = FriendshipStatus.pendingSent;
        }
        _sending = false;
      });
      _scrollToBottom();
      if (res.invitationSent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Message et invitation d\'amitié envoyés à ${widget.otherUser.username}.',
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
        'voice' => '🎤 Message vocal',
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
        if (res.invitationSent) {
          _friendStatus = FriendshipStatus.pendingSent;
        }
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
    return ChatMessageModel(
      id: m.id,
      senderId: m.senderId,
      senderName: m.senderId == _myUid ? 'Moi' : widget.otherUser.username,
      body: m.body,
      messageType: m.messageType,
      mediaUrl: m.mediaUrl,
      mediaName: m.mediaName,
      mediaDurationMs: m.mediaDurationMs,
      replyToId: m.replyToId,
      replyToSenderName: parent == null
          ? null
          : (parent.senderId == _myUid ? 'Moi' : widget.otherUser.username),
      replyToPreview: parent == null ? null : _previewOf(parent),
      isDelivered: m.isDelivered,
      isRead: m.isRead,
      reactions: m.reactions,
      createdAt: m.createdAt,
    );
  }

  String _previewOf(DirectMessage m) {
    return switch (m.messageType) {
      'image' => '📷 Image',
      'document' => '📄 ${m.mediaName ?? 'Document'}',
      'audio' => '🎵 ${m.mediaName ?? 'Audio'}',
      'voice' => '🎤 Message vocal',
      _ => m.body,
    };
  }

  Widget _friendshipChip() {
    final (label, color) = switch (_friendStatus) {
      FriendshipStatus.accepted => ('Amis', const Color(0xFF2ECC71)),
      FriendshipStatus.pendingSent => (
        'Invitation envoyée',
        const Color(0xFFF59E0B),
      ),
      FriendshipStatus.pendingReceived => (
        'Invitation reçue',
        const Color(0xFF3498DB),
      ),
      FriendshipStatus.none => ('Non amis', Colors.grey),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final u = widget.otherUser;

    final showIncomingFriendPrompt =
        !_loading &&
        _friendStatus == FriendshipStatus.pendingReceived &&
        !_promptDismissed &&
        _messages.any((m) => m.senderId == u.id);

    return Scaffold(
      backgroundColor: ngenouBgColor(isDark),
      appBar: AppBar(
        backgroundColor: ngenouCardColor(isDark),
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
              CircleAvatar(
                radius: 18,
                backgroundImage:
                    (u.avatarUrl != null && u.avatarUrl!.isNotEmpty)
                    ? NetworkImage(u.avatarUrl!)
                    : null,
                child: (u.avatarUrl == null || u.avatarUrl!.isEmpty)
                    ? Text(u.username.characters.first.toUpperCase())
                    : null,
              ),
              const SizedBox(width: 10),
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
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (u.isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: Color(0xFF3498DB),
                          ),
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
          if (showIncomingFriendPrompt)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: isDark ? 0.16 : 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: primary.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.person_add_rounded, color: primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${u.username} vous a écrit directement sans que vous soyez encore amis.',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fermer',
                        visualDensity: VisualDensity.compact,
                        onPressed: _dismissPrompt,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Vous pouvez accepter ou rejeter l\'amitié, ou simplement lui répondre sans accepter.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _actingFriend ? null : _acceptFriend,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2ECC71),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Accepter l\'amitié'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _actingFriend ? null : _declineFriend,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Rejeter'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 46,
                            color: primary.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Démarre la conversation avec ${u.username}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                          if (_friendStatus == FriendshipStatus.none) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Une invitation d\'amitié sera envoyée automatiquement avec ton premier message.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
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
          ChatComposerBar(
            controller: _msgCtrl,
            hintText: 'Écrire un message à ${u.username}...',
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
