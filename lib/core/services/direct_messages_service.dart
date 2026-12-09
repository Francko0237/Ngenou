import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'social_friends_service.dart';
import 'social_profile_service.dart';

class DirectMessage {
  final String id;
  final String senderId;
  final String recipientId;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  const DirectMessage({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.body,
    required this.isRead,
    required this.createdAt,
  });

  factory DirectMessage.fromJson(Map<String, dynamic> json) {
    return DirectMessage(
      id: json['id'].toString(),
      senderId: json['sender_id'].toString(),
      recipientId: json['recipient_id'].toString(),
      body: json['body'] as String? ?? '',
      isRead: json['is_read'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
    );
  }
}

class DirectConversationSummary {
  final PublicProfile otherUser;
  final DirectMessage lastMessage;
  final int unreadCount;
  final FriendshipStatus friendshipStatus;
  final String? friendshipId;

  const DirectConversationSummary({
    required this.otherUser,
    required this.lastMessage,
    required this.unreadCount,
    required this.friendshipStatus,
    this.friendshipId,
  });
}

class DirectMessagesService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Charge les messages échangés avec [otherUserId] et marque les messages reçus comme lus.
  static Future<List<DirectMessage>> fetchConversation(
    String otherUserId,
  ) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    final rows = await _client
        .from('direct_messages')
        .select('*')
        .eq('is_deleted', false)
        .or(
          'and(sender_id.eq.$uid,recipient_id.eq.$otherUserId),'
          'and(sender_id.eq.$otherUserId,recipient_id.eq.$uid)',
        )
        .order('created_at', ascending: true)
        .limit(200)
        .timeout(const Duration(seconds: 6));

    final messages = (rows as List)
        .map((e) => DirectMessage.fromJson(e as Map<String, dynamic>))
        .toList();

    // Marquer les messages reçus non lus comme lus en arrière-plan
    final hasUnread = messages.any((m) => m.recipientId == uid && !m.isRead);
    if (hasUnread) {
      _client
          .from('direct_messages')
          .update({'is_read': true})
          .eq('sender_id', otherUserId)
          .eq('recipient_id', uid)
          .eq('is_read', false)
          .then((_) {})
          .catchError((_) {});
    }

    return messages;
  }

  /// Envoie un message direct à [recipientId].
  /// Si les deux utilisateurs ne sont pas encore amis (`FriendshipStatus.none`),
  /// envoie automatiquement une invitation d'amitié et retourne `invitationSent: true`.
  static Future<({DirectMessage message, bool invitationSent})> sendMessage({
    required String recipientId,
    required String body,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) {
      throw Exception('Connecte-toi pour envoyer un message.');
    }
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      throw Exception('Le message ne peut pas être vide.');
    }

    bool invitationSent = false;
    final friendInfo = await SocialFriendsService.getFriendshipStatus(
      recipientId,
    );
    if (friendInfo.status == FriendshipStatus.none) {
      try {
        await SocialFriendsService.sendFriendRequest(recipientId);
        invitationSent = true;
      } catch (_) {
        // Si une invitation existe déjà en concurrence, on continue l'envoi du message
      }
    }

    final inserted = await _client
        .from('direct_messages')
        .insert({
          'sender_id': uid,
          'recipient_id': recipientId,
          'body': trimmed,
        })
        .select()
        .single()
        .timeout(const Duration(seconds: 6));

    return (
      message: DirectMessage.fromJson(inserted),
      invitationSent: invitationSent,
    );
  }

  /// Liste toutes les conversations directes de l'utilisateur courant,
  /// avec le dernier message, le nombre de non-lus et le statut d'amitié.
  static Future<List<DirectConversationSummary>> fetchConversations() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    final rows = await _client
        .from('direct_messages')
        .select('*')
        .eq('is_deleted', false)
        .or('sender_id.eq.$uid,recipient_id.eq.$uid')
        .order('created_at', ascending: false)
        .limit(300)
        .timeout(const Duration(seconds: 6));

    final all = (rows as List)
        .map((e) => DirectMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    if (all.isEmpty) return [];

    final Map<String, DirectMessage> latestByOther = {};
    final Map<String, int> unreadByOther = {};

    for (final m in all) {
      final otherId = m.senderId == uid ? m.recipientId : m.senderId;
      latestByOther.putIfAbsent(otherId, () => m);
      if (m.recipientId == uid && !m.isRead) {
        unreadByOther[otherId] = (unreadByOther[otherId] ?? 0) + 1;
      }
    }

    final otherIds = latestByOther.keys.toList();

    final results = await Future.wait([
      _client
          .from('public_profiles')
          .select('*')
          .inFilter('id', otherIds)
          .timeout(const Duration(seconds: 6)),
      _client
          .from('friendships')
          .select('id, requester_id, addressee_id, status')
          .or('requester_id.eq.$uid,addressee_id.eq.$uid')
          .inFilter('status', ['pending', 'accepted'])
          .timeout(const Duration(seconds: 6)),
    ]);

    final profMap = {
      for (final p in results[0] as List)
        (p as Map<String, dynamic>)['id'].toString(): PublicProfile.fromJson(p),
    };

    final Map<String, ({FriendshipStatus status, String? id})> friendMap = {};
    for (final f in results[1] as List) {
      final row = f as Map<String, dynamic>;
      final isReq = row['requester_id'].toString() == uid;
      final otherId = isReq
          ? row['addressee_id'].toString()
          : row['requester_id'].toString();
      final statusStr = row['status'] as String? ?? '';
      final status = statusStr == 'accepted'
          ? FriendshipStatus.accepted
          : (isReq
                ? FriendshipStatus.pendingSent
                : FriendshipStatus.pendingReceived);
      friendMap[otherId] = (status: status, id: row['id'].toString());
    }

    return otherIds.map((otherId) {
      final fInfo = friendMap[otherId];
      return DirectConversationSummary(
        otherUser:
            profMap[otherId] ??
            PublicProfile(id: otherId, username: 'Apprenant'),
        lastMessage: latestByOther[otherId]!,
        unreadCount: unreadByOther[otherId] ?? 0,
        friendshipStatus: fInfo?.status ?? FriendshipStatus.none,
        friendshipId: fInfo?.id,
      );
    }).toList();
  }

  /// Abonnement Realtime aux nouveaux messages de la conversation avec [otherUserId].
  static RealtimeChannel subscribeToConversation(
    String otherUserId,
    void Function(DirectMessage message) onNewMessage,
  ) {
    final uid = AuthService.currentUser?.id ?? '';
    final channel = _client.channel('dm_${uid}_$otherUserId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'direct_messages',
          callback: (payload) {
            final row = payload.newRecord;
            if (row.isEmpty) return;
            final msg = DirectMessage.fromJson(row);
            final matches =
                (msg.senderId == uid && msg.recipientId == otherUserId) ||
                (msg.senderId == otherUserId && msg.recipientId == uid);
            if (matches) {
              onNewMessage(msg);
            }
          },
        )
        .subscribe();
    return channel;
  }
}
