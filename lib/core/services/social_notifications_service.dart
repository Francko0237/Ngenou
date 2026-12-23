import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'avatar_cache_service.dart';
import 'smart_cache.dart';

class SocialNotificationItem {
  final String id;
  final String? actorId;
  final String? actorName;
  final String? actorAvatarUrl;
  final String type;
  final String title;
  final String body;
  final String? targetId;
  final bool isRead;
  final DateTime createdAt;

  const SocialNotificationItem({
    required this.id,
    this.actorId,
    this.actorName,
    this.actorAvatarUrl,
    required this.type,
    required this.title,
    required this.body,
    this.targetId,
    required this.isRead,
    required this.createdAt,
  });

  factory SocialNotificationItem.fromJson(Map<String, dynamic> json) {
    return SocialNotificationItem(
      id: json['id']?.toString() ?? '',
      actorId: json['actor_id']?.toString(),
      actorName: json['actor_name'] as String?,
      actorAvatarUrl: json['actor_avatar_url'] as String?,
      type: json['type'] as String? ?? 'post_comment',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      targetId: json['target_id']?.toString(),
      isRead: (json['is_read'] as bool?) ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class SocialNotificationsService {
  static final SupabaseClient _client = Supabase.instance.client;
  static const String _prefFriendsKey = 'ngenou_notif_friends_v1';
  static const String _prefInteractionsKey = 'ngenou_notif_interactions_v1';
  static const String _notifCacheKey = 'ngenou_notifications_cache_v1';

  static Future<bool> isFriendNotifEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefFriendsKey) ?? true;
  }

  static Future<void> setFriendNotifEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefFriendsKey, value);
  }

  static Future<bool> isInteractionNotifEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefInteractionsKey) ?? true;
  }

  static Future<void> setInteractionNotifEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefInteractionsKey, value);
  }

  static Future<List<SocialNotificationItem>> getCachedNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notifCacheKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map(
            (e) => SocialNotificationItem.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Récupère les notifications sociales (cache mémoire SWR + cache disque).
  static Future<List<SocialNotificationItem>> fetchNotifications({
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    final prefs = await SharedPreferences.getInstance();
    final rawList =
        await SmartCache.instance.getOrFetch<List<Map<String, dynamic>>>(
      key: 'notifs:list:$limit',
      freshTtl: const Duration(seconds: 30),
      staleTtl: const Duration(minutes: 5),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final rows = await _client
            .from('notifications')
            .select('*')
            .eq('user_id', uid)
            .order('created_at', ascending: false)
            .limit(limit)
            .timeout(const Duration(seconds: 6));

        final list = List<Map<String, dynamic>>.from(rows);
        final actorIds = list
            .map((r) => r['actor_id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList();
        if (actorIds.isNotEmpty) {
          try {
            final profRows = await _client
                .from('public_profiles')
                .select('id, username, avatar_url')
                .inFilter('id', actorIds)
                .timeout(const Duration(seconds: 5));
            final pMap = <String, Map<String, dynamic>>{
              for (final p in profRows as List)
                (p as Map<String, dynamic>)['id'].toString(): p,
            };
            for (final item in list) {
              final aid = item['actor_id']?.toString() ?? '';
              final prof = pMap[aid];
              if (prof != null) {
                item['actor_name'] = prof['username'] as String?;
                final avatar = prof['avatar_url'] as String?;
                item['actor_avatar_url'] = avatar;
                AvatarCacheService.instance.prefetch(avatar);
              }
            }
          } catch (_) {}
        }
        await prefs.setString(_notifCacheKey, jsonEncode(list));
        return list;
      },
    );

    final friendsEnabled = await isFriendNotifEnabled();
    final interactionsEnabled = await isInteractionNotifEnabled();

    return rawList.map(SocialNotificationItem.fromJson).where((n) {
      if (!friendsEnabled &&
          (n.type == 'friend_request' || n.type == 'friend_accepted')) {
        return false;
      }
      if (!interactionsEnabled &&
          (n.type == 'post_comment' || n.type == 'post_reaction')) {
        return false;
      }
      return true;
    }).toList();
  }

  static Future<int> fetchUnreadCount({bool forceRefresh = false}) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return 0;
    try {
      final rows = await SmartCache.instance.getOrFetch<List<dynamic>>(
        key: 'notifs:unread_count',
        freshTtl: const Duration(seconds: 30),
        staleTtl: const Duration(minutes: 3),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final res = await _client
              .from('notifications')
              .select('id, type')
              .eq('user_id', uid)
              .eq('is_read', false)
              .limit(50)
              .timeout(const Duration(seconds: 5));
          return res as List<dynamic>;
        },
      );

      final friendsEnabled = await isFriendNotifEnabled();
      final interactionsEnabled = await isInteractionNotifEnabled();
      int count = 0;
      for (final r in rows) {
        final t = r['type'] as String? ?? '';
        if (!friendsEnabled &&
            (t == 'friend_request' || t == 'friend_accepted')) {
          continue;
        }
        if (!interactionsEnabled &&
            (t == 'post_comment' || t == 'post_reaction')) {
          continue;
        }
        count++;
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> markAsRead(String notificationId) async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
    SmartCache.instance.invalidatePrefix('notifs:');
  }

  static Future<void> markAllAsRead() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', uid)
        .eq('is_read', false);
    SmartCache.instance.invalidatePrefix('notifs:');
  }
}
