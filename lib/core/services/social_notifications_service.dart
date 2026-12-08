import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class SocialNotificationItem {
  final String id;
  final String? actorId;
  final String type;
  final String title;
  final String body;
  final String? targetId;
  final bool isRead;
  final DateTime createdAt;

  const SocialNotificationItem({
    required this.id,
    this.actorId,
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

  /// Récupère les notifications sociales (filtrées selon les préférences locales).
  static Future<List<SocialNotificationItem>> fetchNotifications({
    int limit = 40,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];

    try {
      final rows = await _client
          .from('notifications')
          .select('*')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(limit);

      final friendsEnabled = await isFriendNotifEnabled();
      final interactionsEnabled = await isInteractionNotifEnabled();

      return (rows as List)
          .map((e) => SocialNotificationItem.fromJson(e as Map<String, dynamic>))
          .where((n) {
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
    } catch (_) {
      return [];
    }
  }

  static Future<int> fetchUnreadCount() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return 0;
    try {
      final list = await fetchNotifications(limit: 50);
      return list.where((n) => !n.isRead).length;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> markAsRead(String notificationId) async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  static Future<void> markAllAsRead() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', uid)
        .eq('is_read', false);
  }
}
