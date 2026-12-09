import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
import 'public_profile_page.dart';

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
      (msg) {
        if (!mounted) return;
        if (_messages.any((m) => m.id == msg.id)) return;
        setState(() => _messages.add(msg));
        _scrollToBottom();
      },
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

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final res = await DirectMessagesService.sendMessage(
        recipientId: widget.otherUser.id,
        body: text,
      );
      _msgCtrl.clear();
      if (!mounted) return;
      setState(() {
        if (!_messages.any((m) => m.id == res.message.id)) {
          _messages.add(res.message);
        }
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
                      final isMine = m.senderId == _myUid;
                      final timeStr =
                          '${m.createdAt.toLocal().hour.toString().padLeft(2, '0')}:${m.createdAt.toLocal().minute.toString().padLeft(2, '0')}';

                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isMine
                                ? primary
                                : (isDark
                                      ? const Color(0xFF1F2330)
                                      : Colors.white),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isMine ? 16 : 4),
                              bottomRight: Radius.circular(isMine ? 4 : 16),
                            ),
                            border: isMine
                                ? null
                                : Border.all(color: ngenouBorderColor(isDark)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                m.body,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: isMine
                                      ? Colors.white
                                      : (isDark
                                            ? Colors.white
                                            : Colors.black87),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                timeStr,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isMine
                                      ? Colors.white70
                                      : Colors.grey.shade500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: ngenouCardColor(isDark),
                border: Border(
                  top: BorderSide(color: ngenouBorderColor(isDark)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: ngenouInputDecoration(
                        context,
                        hintText: 'Écrire un message à ${u.username}...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending ? null : _send,
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(14),
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
