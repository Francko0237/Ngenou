import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import 'auth_service.dart';
import 'avatar_cache_service.dart';
import 'media_offline_cache_service.dart';
import 'social_friends_service.dart';
import 'social_offline_cache.dart';
import 'social_profile_service.dart';

class DirectMessage {
  final String id;
  final String senderId;
  final String recipientId;
  final String body;
  final String messageType; // text | image | document | audio | voice
  final String? mediaUrl;
  final String? mediaName;
  final int? mediaDurationMs;
  final String? replyToId;
  final bool isRead;
  final bool isDelivered;
  final DateTime createdAt;
  final Map<String, List<String>> reactions;

  const DirectMessage({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.body,
    this.messageType = 'text',
    this.mediaUrl,
    this.mediaName,
    this.mediaDurationMs,
    this.replyToId,
    required this.isRead,
    this.isDelivered = true,
    required this.createdAt,
    this.reactions = const {},
  });

  DirectMessage copyWith({Map<String, List<String>>? reactions}) {
    return DirectMessage(
      id: id,
      senderId: senderId,
      recipientId: recipientId,
      body: body,
      messageType: messageType,
      mediaUrl: mediaUrl,
      mediaName: mediaName,
      mediaDurationMs: mediaDurationMs,
      replyToId: replyToId,
      isRead: isRead,
      isDelivered: isDelivered,
      createdAt: createdAt,
      reactions: reactions ?? this.reactions,
    );
  }

  factory DirectMessage.fromJson(
    Map<String, dynamic> json, {
    Map<String, List<String>> reactions = const {},
  }) {
    return DirectMessage(
      id: json['id'].toString(),
      senderId: json['sender_id'].toString(),
      recipientId: json['recipient_id'].toString(),
      body: json['body'] as String? ?? '',
      messageType: json['message_type'] as String? ?? 'text',
      mediaUrl: json['media_url'] as String?,
      mediaName: json['media_name'] as String?,
      mediaDurationMs: json['media_duration_ms'] as int?,
      replyToId: json['reply_to_id']?.toString(),
      isRead: json['is_read'] as bool? ?? false,
      isDelivered:
          json['delivered_at'] != null ||
          (json['is_delivered'] as bool? ?? false) ||
          (json['is_read'] as bool? ?? false),
      createdAt:
          DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
      reactions: reactions,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sender_id': senderId,
    'recipient_id': recipientId,
    'body': body,
    'message_type': messageType,
    'media_url': mediaUrl,
    'media_name': mediaName,
    'media_duration_ms': mediaDurationMs,
    'reply_to_id': replyToId,
    'is_read': isRead,
    'is_delivered': isDelivered,
    'created_at': createdAt.toIso8601String(),
    'reactions': reactions,
  };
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

  static const String _convsCacheFile = 'dm_conversations';

  /// Lit immédiatement les messages d'une conversation depuis le cache disque.
  static Future<List<DirectMessage>> getCachedConversation(
    String otherUserId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.dmMessagesKey(otherUserId),
    );
    if (raw is! List) return [];
    try {
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final rawReact = m['reactions'];
        final reactions = <String, List<String>>{};
        if (rawReact is Map) {
          rawReact.forEach((k, v) {
            if (v is List) {
              reactions[k.toString()] = v.map((x) => x.toString()).toList();
            }
          });
        }
        return DirectMessage.fromJson(m, reactions: reactions);
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Lit immédiatement la liste des conversations directes depuis le cache disque.
  static Future<List<DirectConversationSummary>> getCachedConversations() async {
    final raw = await SocialOfflineCache.instance.readJson(_convsCacheFile);
    if (raw is! List) return [];
    try {
      final list = raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final user = PublicProfile.fromJson(
          Map<String, dynamic>.from(m['other_user'] as Map),
        );
        AvatarCacheService.instance.prefetch(user.avatarUrl);
        final statusStr = m['friendship_status'] as String? ?? 'none';
        final status = switch (statusStr) {
          'accepted' => FriendshipStatus.accepted,
          'pendingSent' => FriendshipStatus.pendingSent,
          'pendingReceived' => FriendshipStatus.pendingReceived,
          _ => FriendshipStatus.none,
        };
        return DirectConversationSummary(
          otherUser: user,
          lastMessage: DirectMessage.fromJson(
            Map<String, dynamic>.from(m['last_message'] as Map),
          ),
          unreadCount: (m['unread_count'] as num?)?.toInt() ?? 0,
          friendshipStatus: status,
          friendshipId: m['friendship_id'] as String?,
        );
      }).toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  /// Charge les messages + réactions échangés avec [otherUserId]
  /// et marque les messages reçus comme lus (avec cache hors-ligne).
  static Future<List<DirectMessage>> fetchConversation(
    String otherUserId,
  ) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    try {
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

      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isEmpty) {
        await SocialOfflineCache.instance.writeJson(
          SocialOfflineCache.dmMessagesKey(otherUserId),
          [],
        );
        return [];
      }

      final msgIds = list.map((e) => e['id'].toString()).toList();
      final Map<String, Map<String, List<String>>> reactionsByMsg = {};
      try {
        final reactRows = await _client
            .from('direct_message_reactions')
            .select('message_id, user_id, emoji')
            .inFilter('message_id', msgIds)
            .timeout(const Duration(seconds: 5));
        for (final r in reactRows as List) {
          final m = r as Map<String, dynamic>;
          final mid = m['message_id'].toString();
          final emoji = m['emoji'] as String? ?? '';
          final userId = m['user_id'].toString();
          if (emoji.isEmpty) continue;
          reactionsByMsg
              .putIfAbsent(mid, () => {})
              .putIfAbsent(emoji, () => [])
              .add(userId);
        }
      } catch (_) {}

      final messages = list
          .map(
            (e) => DirectMessage.fromJson(
              e,
              reactions: reactionsByMsg[e['id'].toString()] ?? const {},
            ),
          )
          .toList();

      final toCache = messages.length > SocialOfflineCache.maxCachedMessages
          ? messages.sublist(
              messages.length - SocialOfflineCache.maxCachedMessages,
            )
          : messages;
      await SocialOfflineCache.instance.writeJson(
        SocialOfflineCache.dmMessagesKey(otherUserId),
        toCache.map((m) => m.toJson()).toList(),
      );

      // Précharger automatiquement les images/vocaux/audios des 15 derniers messages
      final recentStart = messages.length > 15 ? messages.length - 15 : 0;
      for (final m in messages.sublist(recentStart)) {
        if ((m.messageType == 'image' ||
                m.messageType == 'voice' ||
                m.messageType == 'audio') &&
            m.mediaUrl != null &&
            m.mediaUrl!.isNotEmpty) {
          MediaOfflineCacheService.instance.prefetch(
            m.mediaUrl,
            fileName: m.mediaName ?? (m.messageType == 'voice' ? 'voice.m4a' : null),
          );
        }
      }

      final hasUnread = messages.any((m) => m.recipientId == uid && !m.isRead);
      if (hasUnread) {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        _client
            .from('direct_messages')
            .update({
              'is_read': true,
              'read_at': nowIso,
              'delivered_at': nowIso,
            })
            .eq('sender_id', otherUserId)
            .eq('recipient_id', uid)
            .eq('is_read', false)
            .then((_) {})
            .catchError((_) {});
      }

      return messages;
    } catch (_) {
      return getCachedConversation(otherUserId);
    }
  }

  /// Envoie un message direct (texte, image, document, audio ou vocal) à [recipientId].
  /// Envoie automatiquement une invitation d'amitié si [FriendshipStatus.none].
  static Future<({DirectMessage message, bool invitationSent})> sendMessage({
    required String recipientId,
    required String body,
    String messageType = 'text',
    String? mediaUrl,
    String? mediaName,
    int? mediaDurationMs,
    String? replyToId,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) {
      throw Exception(AppL10n.tr('services.err_login_message'));
    }
    final trimmed = body.trim();
    if (trimmed.isEmpty && mediaUrl == null) {
      throw Exception(AppL10n.tr('services.err_empty_message'));
    }

    bool invitationSent = false;
    final friendInfo = await SocialFriendsService.getFriendshipStatus(
      recipientId,
    );
    if (friendInfo.status == FriendshipStatus.none) {
      try {
        await SocialFriendsService.sendFriendRequest(recipientId);
        invitationSent = true;
      } catch (_) {}
    }

    final inserted = await _client
        .from('direct_messages')
        .insert({
          'sender_id': uid,
          'recipient_id': recipientId,
          'body': trimmed,
          'message_type': messageType,
          if (mediaUrl != null) 'media_url': mediaUrl,
          if (mediaName != null) 'media_name': mediaName,
          if (mediaDurationMs != null) 'media_duration_ms': mediaDurationMs,
          if (replyToId != null) 'reply_to_id': replyToId,
        })
        .select()
        .single()
        .timeout(const Duration(seconds: 6));

    return (
      message: DirectMessage.fromJson(inserted),
      invitationSent: invitationSent,
    );
  }

  static Future<void> toggleReaction({
    required String messageId,
    required String emoji,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || messageId.startsWith('temp_')) return;

    final existingRows = await _client
        .from('direct_message_reactions')
        .select('id, emoji')
        .eq('message_id', messageId)
        .eq('user_id', uid);

    final targetNorm = emoji.replaceAll('\uFE0F', '').trim();
    final rows = List<Map<String, dynamic>>.from(existingRows as List);
    final alreadySame = rows.any(
      (r) =>
          (r['emoji']?.toString() ?? '').replaceAll('\uFE0F', '').trim() ==
          targetNorm,
    );

    if (rows.isNotEmpty) {
      await _client
          .from('direct_message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', uid);
    }

    if (!alreadySame) {
      await _client.from('direct_message_reactions').insert({
        'message_id': messageId,
        'user_id': uid,
        'emoji': emoji,
      });
    }
  }

  /// Liste toutes les conversations directes de l'utilisateur courant.
  static Future<List<DirectConversationSummary>> fetchConversations() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    try {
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
      if (all.isEmpty) {
        await SocialOfflineCache.instance.writeJson(_convsCacheFile, []);
        return [];
      }

      // Marquer comme reçus (delivered_at) les messages entrants non encore livrés
      final undeliveredIds = all
          .where((m) => m.recipientId == uid && !m.isDelivered)
          .map((m) => m.id)
          .toList();
      if (undeliveredIds.isNotEmpty) {
        _client
            .from('direct_messages')
            .update({'delivered_at': DateTime.now().toUtc().toIso8601String()})
            .inFilter('id', undeliveredIds)
            .then((_) {})
            .catchError((_) {});
      }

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
      await SocialProfileService.cachePublicProfiles(profMap.values);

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

      final summaries = otherIds.map((otherId) {
        final fInfo = friendMap[otherId];
        final user =
            profMap[otherId] ??
            PublicProfile(id: otherId, username: 'Apprenant');
        AvatarCacheService.instance.prefetch(user.avatarUrl);
        return DirectConversationSummary(
          otherUser: user,
          lastMessage: latestByOther[otherId]!,
          unreadCount: unreadByOther[otherId] ?? 0,
          friendshipStatus: fInfo?.status ?? FriendshipStatus.none,
          friendshipId: fInfo?.id,
        );
      }).toList();

      await SocialOfflineCache.instance.writeJson(
        _convsCacheFile,
        summaries
            .map(
              (s) => {
                'other_user': s.otherUser.toJson(),
                'last_message': s.lastMessage.toJson(),
                'unread_count': s.unreadCount,
                'friendship_status': s.friendshipStatus.name,
                'friendship_id': s.friendshipId,
              },
            )
            .toList(),
      );
      return summaries;
    } catch (_) {
      return getCachedConversations();
    }
  }

  /// Abonnement Realtime aux nouveaux messages & mises à jour de lecture.
  static RealtimeChannel subscribeToConversation(
    String otherUserId,
    void Function() onChanged,
  ) {
    final uid = AuthService.currentUser?.id ?? '';
    final channel = _client.channel('dm_${uid}_$otherUserId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'direct_messages',
          callback: (payload) {
            final row = payload.newRecord.isNotEmpty
                ? payload.newRecord
                : payload.oldRecord;
            if (row.isEmpty) return;
            final s = row['sender_id']?.toString();
            final r = row['recipient_id']?.toString();
            if ((s == uid && r == otherUserId) ||
                (s == otherUserId && r == uid)) {
              onChanged();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'direct_message_reactions',
          callback: (_) => onChanged(),
        )
        .subscribe();
    return channel;
  }
}
