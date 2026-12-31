import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import 'app_flow_service.dart';
import 'app_update_service.dart';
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

  SocialNotificationItem copyWith({bool? isRead}) {
    return SocialNotificationItem(
      id: id,
      actorId: actorId,
      actorName: actorName,
      actorAvatarUrl: actorAvatarUrl,
      type: type,
      title: title,
      body: body,
      targetId: targetId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}

class SocialNotificationsService {
  static final SupabaseClient _client = Supabase.instance.client;
  static const String _prefFriendsKey = 'ngenou_notif_friends_v1';
  static const String _prefInteractionsKey = 'ngenou_notif_interactions_v1';
  static const String appUpdateIdPrefix = '__app_update__:';
  static String _cacheKeyFor(String uid) => 'ngenou_notifications_cache_$uid';
  static String _readUpdateKey(String uid, String releaseKey) =>
      'ngenou_read_update_${uid}_$releaseKey';

  static SocialNotificationItem _buildVirtualUpdateItem({
    required String uid,
    required AppReleaseInfo release,
    required SharedPreferences prefs,
  }) {
    final isRead = prefs.getBool(_readUpdateKey(uid, release.releaseKey)) ?? false;
    final createdAt = AppUpdateService.getOrInitSeenAt(prefs, release);
    final bodyText = release.title.trim().isNotEmpty
        ? '${release.title.trim()} — ${AppL10n.tr('update.notif_cta')}'
        : AppL10n.tr('update.notif_body_default');

    return SocialNotificationItem(
      id: '$appUpdateIdPrefix${release.releaseKey}',
      type: 'app_update',
      targetId: release.releaseKey,
      title: AppL10n.tr('update.notif_title', {
        'version': release.displayVersion,
      }),
      body: bodyText,
      isRead: isRead,
      createdAt: createdAt,
    );
  }

  static List<SocialNotificationItem> _prependUpdateIfNeeded({
    required List<SocialNotificationItem> items,
    required String uid,
    required AppReleaseInfo? release,
    required SharedPreferences prefs,
  }) {
    if (release == null) return items;
    final hasMatchingDbUpdate = items.any(
      (n) =>
          (n.type == 'app_update' || n.type == 'new_release') &&
          (n.targetId == release.id || n.targetId == release.releaseKey),
    );
    if (hasMatchingDbUpdate) return items;
    final virtual = _buildVirtualUpdateItem(
      uid: uid,
      release: release,
      prefs: prefs,
    );
    return [virtual, ...items];
  }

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
    final uid = AuthService.currentUser?.id;
    if (uid == null) return [];
    final prefs = await SharedPreferences.getInstance();
    final cachedRelease = await AppUpdateService.getCachedLatestUpdate();
    final raw = prefs.getString(_cacheKeyFor(uid));
    List<SocialNotificationItem> items = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        items = list
            .map(
              (e) => SocialNotificationItem.fromJson(e as Map<String, dynamic>),
            )
            .toList();
      } catch (_) {}
    }
    return _prependUpdateIfNeeded(
      items: items,
      uid: uid,
      release: cachedRelease,
      prefs: prefs,
    );
  }

  static Future<void> _updateLocalCacheRead({
    required String uid,
    String? id,
    String? type,
    String? targetId,
    bool markAll = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _cacheKeyFor(uid);
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      bool changed = false;
      for (final item in list) {
        final match =
            markAll ||
            (id != null && item['id']?.toString() == id) ||
            (type != null &&
                targetId != null &&
                item['type']?.toString() == type &&
                item['target_id']?.toString() == targetId);
        if (match && item['is_read'] != true) {
          item['is_read'] = true;
          changed = true;
        }
      }
      if (changed) {
        await prefs.setString(key, jsonEncode(list));
      }
    } catch (_) {}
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
        await prefs.setString(_cacheKeyFor(uid), jsonEncode(list));
        return list;
      },
    );

    final friendsEnabled = await isFriendNotifEnabled();
    final interactionsEnabled = await isInteractionNotifEnabled();

    final items = rawList.map(SocialNotificationItem.fromJson).where((n) {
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

    AppReleaseInfo? latestUpdate;
    try {
      latestUpdate = await AppUpdateService.fetchLatestUpdate(
        forceRefresh: forceRefresh,
      );
    } catch (_) {
      latestUpdate = await AppUpdateService.getCachedLatestUpdate();
    }

    return _prependUpdateIfNeeded(
      items: items,
      uid: uid,
      release: latestUpdate,
      prefs: prefs,
    );
  }

  static Future<int> fetchUnreadCount({bool forceRefresh = false}) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return 0;
    int count = 0;
    bool hasUnreadDbUpdate = false;
    try {
      final rows = await SmartCache.instance.getOrFetch<List<dynamic>>(
        key: 'notifs:unread_count',
        freshTtl: const Duration(seconds: 30),
        staleTtl: const Duration(minutes: 3),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final res = await _client
              .from('notifications')
              .select('id, type, target_id')
              .eq('user_id', uid)
              .eq('is_read', false)
              .limit(50)
              .timeout(const Duration(seconds: 5));
          return res as List<dynamic>;
        },
      );

      final friendsEnabled = await isFriendNotifEnabled();
      final interactionsEnabled = await isInteractionNotifEnabled();
      final seenReactionTargets = <String>{};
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
        if (t == 'app_update' || t == 'new_release') {
          hasUnreadDbUpdate = true;
        }
        if (t == 'post_reaction') {
          final targetId = r['target_id']?.toString() ?? '';
          if (targetId.isNotEmpty) {
            if (seenReactionTargets.contains(targetId)) continue;
            seenReactionTargets.add(targetId);
          }
        }
        count++;
      }
    } catch (_) {}

    if (!hasUnreadDbUpdate) {
      try {
        AppReleaseInfo? latestUpdate;
        try {
          latestUpdate = await AppUpdateService.fetchLatestUpdate(
            forceRefresh: forceRefresh,
          );
        } catch (_) {
          latestUpdate = await AppUpdateService.getCachedLatestUpdate();
        }
        if (latestUpdate != null) {
          // Si une notification persistante existe déjà en base (lue ou non),
          // l'état `is_read` de la base fait foi — ne pas compter de doublon virtuel.
          bool existsInDb = false;
          try {
            final existing = await _client
                .from('notifications')
                .select('id')
                .eq('user_id', uid)
                .eq('type', 'app_update')
                .eq('target_id', latestUpdate.id)
                .maybeSingle()
                .timeout(const Duration(seconds: 4));
            existsInDb = existing != null;
          } catch (_) {}

          if (!existsInDb) {
            final prefs = await SharedPreferences.getInstance();
            final isRead =
                prefs.getBool(_readUpdateKey(uid, latestUpdate.releaseKey)) ??
                false;
            if (!isRead) count++;
          }
        }
      } catch (_) {}
    }

    return count;
  }

  static Future<void> markAsRead(String notificationId) async {
    final uid = AuthService.currentUser?.id;
    if (notificationId.startsWith(appUpdateIdPrefix)) {
      if (uid != null) {
        final releaseKey = notificationId.substring(appUpdateIdPrefix.length);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_readUpdateKey(uid, releaseKey), true);
      }
      SmartCache.instance.invalidatePrefix('notifs:');
      AppFlowService.notifySocialDataChanged();
      return;
    }

    final query = _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
    if (uid != null) {
      await query.eq('user_id', uid);
      await _updateLocalCacheRead(uid: uid, id: notificationId);
    } else {
      await query;
    }
    SmartCache.instance.invalidatePrefix('notifs:');
  }

  /// Marque comme lues toutes les notifications regroupées d'un même type et cible
  /// (ex: plusieurs réactions sur la même publication).
  static Future<void> markTargetAsRead({
    required String type,
    required String targetId,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || targetId.isEmpty) return;
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', uid)
        .eq('type', type)
        .eq('target_id', targetId)
        .eq('is_read', false);
    await _updateLocalCacheRead(uid: uid, type: type, targetId: targetId);
    SmartCache.instance.invalidatePrefix('notifs:');
  }

  static Future<void> markAllAsRead() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    try {
      await _client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', uid)
          .eq('is_read', false);
    } catch (_) {}
    await _updateLocalCacheRead(uid: uid, markAll: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedRelease = await AppUpdateService.getCachedLatestUpdate();
      if (cachedRelease != null) {
        await prefs.setBool(
          _readUpdateKey(uid, cachedRelease.releaseKey),
          true,
        );
      }
      AppReleaseInfo? liveRelease;
      try {
        liveRelease = await AppUpdateService.fetchLatestUpdate();
      } catch (_) {}
      if (liveRelease != null) {
        await prefs.setBool(_readUpdateKey(uid, liveRelease.releaseKey), true);
      }
    } catch (_) {}
    SmartCache.instance.invalidatePrefix('notifs:');
    AppFlowService.notifySocialDataChanged();
  }
}
