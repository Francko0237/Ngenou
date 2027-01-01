import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_flow_service.dart';
import 'auth_service.dart';
import 'chat_sound_service.dart';
import 'schedule_notification_service.dart';
import 'smart_cache.dart';
import 'social_notifications_service.dart';

/// Service temps réel des compteurs de messages/demandes non lus
/// (messages directs, demandes d'amitié, messages de groupe/projet, invitations).
/// Joue également le son distinct de réception lorsqu'un message arrive
/// hors de la conversation actuellement ouverte.
class SocialUnreadService extends ChangeNotifier {
  SocialUnreadService._();
  static final SocialUnreadService instance = SocialUnreadService._();

  final SupabaseClient _client = Supabase.instance.client;

  final Map<String, int> dmUnreadByUser = {};
  int pendingFriendRequests = 0;
  final Map<String, int> groupUnreadByGroup = {};
  int pendingGroupInvitations = 0;
  final Set<String> _myGroupIds = {};
  final Map<String, String> _senderNameCache = {};
  final Map<String, String> _groupNameCache = {};

  RealtimeChannel? _channel;
  Timer? _refreshDebounce;
  bool _started = false;
  bool _refreshing = false;

  int get totalDmUnread =>
      dmUnreadByUser.values.fold<int>(0, (sum, v) => sum + v);

  int get totalFriendsBadge => totalDmUnread + pendingFriendRequests;

  int get totalGroupMessagesUnread =>
      groupUnreadByGroup.values.fold<int>(0, (sum, v) => sum + v);

  int get totalGroupsBadge =>
      totalGroupMessagesUnread + pendingGroupInvitations;

  int get totalCommunityBadge => totalFriendsBadge + totalGroupsBadge;

  int unreadForUser(String userId) => dmUnreadByUser[userId] ?? 0;

  int unreadForGroup(String groupId) => groupUnreadByGroup[groupId] ?? 0;

  void start() {
    if (_started || !AuthService.isAuthenticated) return;
    _started = true;
    _subscribeRealtime();
    refresh(force: true);
  }

  void stop() {
    _started = false;
    _refreshDebounce?.cancel();
    _refreshDebounce = null;
    if (_channel != null) {
      try {
        _client.removeChannel(_channel!);
      } catch (_) {}
      _channel = null;
    }
    dmUnreadByUser.clear();
    pendingFriendRequests = 0;
    groupUnreadByGroup.clear();
    pendingGroupInvitations = 0;
    _myGroupIds.clear();
    _senderNameCache.clear();
    _groupNameCache.clear();
    notifyListeners();
  }

  void _scheduleRefresh() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 500), () {
      refresh(force: true);
    });
  }

  Future<String> _resolveSenderName(String userId) async {
    final cached = _senderNameCache[userId];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final row = await _client
          .from('public_profiles')
          .select('username')
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      final name = row?['username']?.toString().trim() ?? '';
      if (name.isNotEmpty) {
        _senderNameCache[userId] = name;
        return name;
      }
    } catch (_) {}
    return 'Ngenou';
  }

  Future<String> _resolveGroupName(String groupId) async {
    final cached = _groupNameCache[groupId];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final row = await _client
          .from('study_groups')
          .select('name')
          .eq('id', groupId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      final name = row?['name']?.toString().trim() ?? '';
      if (name.isNotEmpty) {
        _groupNameCache[groupId] = name;
        return name;
      }
    } catch (_) {}
    return 'Groupe';
  }

  String _previewMessageRow(Map<String, dynamic> row) {
    final type = row['message_type']?.toString() ?? 'text';
    final body = row['body']?.toString().trim() ?? '';
    return switch (type) {
      'image' => body.isNotEmpty && body != '📷 Image' ? '📷 $body' : '📷 Image',
      'voice' => '🎤 Message vocal',
      'audio' => '🎵 ${row['media_name'] ?? 'Audio'}',
      'document' => '📄 ${row['media_name'] ?? 'Document'}',
      'call_log' => body.isNotEmpty ? '📞 $body' : '📞 Appel manqué',
      _ => body.isNotEmpty ? body : 'Nouveau message',
    };
  }

  Future<void> _showDmSystemNotif({
    required String senderId,
    required Map<String, dynamic> row,
  }) async {
    final sender = await _resolveSenderName(senderId);
    final preview = _previewMessageRow(row);
    await ScheduleNotificationService.showTypedNotification(
      type: 'direct_message',
      title: sender,
      body: preview,
      dedupeKey: 'dm_${row['id'] ?? senderId}_${DateTime.now().millisecondsSinceEpoch ~/ 2000}',
      payload: jsonEncode({
        '__kind': 'dm',
        'sender_id': senderId,
      }),
    );
  }

  Future<void> _showGroupSystemNotif({
    required String groupId,
    required String senderId,
    required Map<String, dynamic> row,
  }) async {
    final results = await Future.wait([
      _resolveGroupName(groupId),
      _resolveSenderName(senderId),
    ]);
    final preview = _previewMessageRow(row);
    await ScheduleNotificationService.showTypedNotification(
      type: 'direct_message',
      title: results[0],
      body: '${results[1]} : $preview',
      dedupeKey: 'gm_${row['id'] ?? groupId}_${DateTime.now().millisecondsSinceEpoch ~/ 2000}',
      payload: jsonEncode({
        '__kind': 'group',
        'group_id': groupId,
      }),
    );
  }

  Future<void> _handleRealtimeNotificationRow(Map<String, dynamic> row) async {
    final type = row['type']?.toString() ?? '';
    final title = row['title']?.toString().trim() ?? 'Ngenou';
    final body = row['body']?.toString().trim() ?? '';
    final targetId = row['target_id']?.toString();
    final actorId = row['actor_id']?.toString();
    final isRead = row['is_read'] as bool? ?? false;

    SmartCache.instance.invalidatePrefix('notifs:');
    AppFlowService.notifySocialDataChanged();
    if (isRead) return;

    if (type == 'friend_request' || type == 'friend_accepted') {
      if (!await SocialNotificationsService.isFriendNotifEnabled()) return;
    } else if (type == 'post_comment' || type == 'post_reaction') {
      if (!await SocialNotificationsService.isInteractionNotifEnabled()) return;
    } else if (type == 'direct_message' || type == 'call_invite') {
      // Déjà géré par le listener direct_messages ou CallService (évite le doublon)
      return;
    }

    ChatSoundService.instance.playReceivedOutside();
    await ScheduleNotificationService.showTypedNotification(
      type: type,
      title: title,
      body: body,
      dedupeKey: 'notif_${row['id'] ?? '${type}_$targetId'}',
      payload: jsonEncode({
        '__kind': type == 'app_update' || type == 'new_release'
            ? 'app_update'
            : 'social',
        'type': type,
        'target_id': targetId,
        'actor_id': actorId,
      }),
    );
  }

  void _subscribeRealtime() {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return;
    try {
      _channel?.unsubscribe();
      _channel = _client
          .channel('ngenou_social_unread_$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'direct_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'recipient_id',
              value: uid,
            ),
            callback: (payload) {
              final row = payload.newRecord;
              final senderId = row['sender_id']?.toString() ?? '';
              final isRead = row['is_read'] as bool? ?? false;
              final isDeleted = row['is_deleted'] as bool? ?? false;
              if (senderId.isEmpty || senderId == uid || isRead || isDeleted) {
                return;
              }
              if (ChatSoundService.instance.activeConversationKey !=
                  'dm_$senderId') {
                dmUnreadByUser[senderId] = (dmUnreadByUser[senderId] ?? 0) + 1;
                notifyListeners();
                ChatSoundService.instance.playReceivedOutside();
                unawaited(_showDmSystemNotif(senderId: senderId, row: row));
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'direct_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'recipient_id',
              value: uid,
            ),
            callback: (_) => _scheduleRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'group_messages',
            callback: (payload) {
              final row = payload.newRecord;
              final groupId = row['group_id']?.toString() ?? '';
              final senderId = row['sender_id']?.toString() ?? '';
              final isDeleted = row['is_deleted'] as bool? ?? false;
              if (groupId.isEmpty ||
                  senderId.isEmpty ||
                  senderId == uid ||
                  isDeleted) {
                return;
              }
              if (!_myGroupIds.contains(groupId)) return;
              if (ChatSoundService.instance.activeConversationKey !=
                  'group_$groupId') {
                groupUnreadByGroup[groupId] =
                    (groupUnreadByGroup[groupId] ?? 0) + 1;
                notifyListeners();
                ChatSoundService.instance.playReceivedOutside();
                unawaited(
                  _showGroupSystemNotif(
                    groupId: groupId,
                    senderId: senderId,
                    row: row,
                  ),
                );
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) {
              unawaited(_handleRealtimeNotificationRow(payload.newRecord));
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'friendships',
            callback: (_) => _scheduleRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'group_invitations',
            callback: (_) => _scheduleRefresh(),
          )
          .subscribe();
    } catch (_) {}
  }

  Future<void> refresh({bool force = false}) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || (_refreshing && !force)) return;
    _refreshing = true;
    try {
      final results = await Future.wait([
        _client
            .from('direct_messages')
            .select('sender_id')
            .eq('recipient_id', uid)
            .eq('is_read', false)
            .eq('is_deleted', false)
            .timeout(const Duration(seconds: 6)),
        _client
            .from('friendships')
            .select('id')
            .eq('addressee_id', uid)
            .eq('status', 'pending')
            .timeout(const Duration(seconds: 6)),
        _client
            .from('group_invitations')
            .select('id')
            .eq('invitee_id', uid)
            .eq('status', 'pending')
            .timeout(const Duration(seconds: 6)),
        _client
            .from('group_members')
            .select('group_id')
            .eq('user_id', uid)
            .neq('status', 'banned')
            .timeout(const Duration(seconds: 6)),
      ]);

      final dmCounts = <String, int>{};
      for (final r in results[0] as List) {
        final sid = (r as Map<String, dynamic>)['sender_id']?.toString() ?? '';
        if (sid.isEmpty || sid == uid) continue;
        if (ChatSoundService.instance.activeConversationKey == 'dm_$sid') {
          continue;
        }
        dmCounts[sid] = (dmCounts[sid] ?? 0) + 1;
      }

      final pendingFriends = (results[1] as List).length;
      final pendingInvites = (results[2] as List).length;

      final groupIds = <String>{};
      for (final r in results[3] as List) {
        final gid = (r as Map<String, dynamic>)['group_id']?.toString() ?? '';
        if (gid.isNotEmpty) groupIds.add(gid);
      }

      final groupCounts = <String, int>{};
      if (groupIds.isNotEmpty) {
        try {
          final gmRows = await _client
              .from('group_messages')
              .select('group_id, sender_id, read_by')
              .inFilter('group_id', groupIds.toList())
              .eq('is_deleted', false)
              .neq('sender_id', uid)
              .order('created_at', ascending: false)
              .limit(300)
              .timeout(const Duration(seconds: 6));

          for (final r in gmRows as List) {
            final m = r as Map<String, dynamic>;
            final gid = m['group_id']?.toString() ?? '';
            if (gid.isEmpty) continue;
            if (ChatSoundService.instance.activeConversationKey ==
                'group_$gid') {
              continue;
            }
            final readBy = (m['read_by'] as List?)
                    ?.map((e) => e.toString())
                    .toSet() ??
                const <String>{};
            if (!readBy.contains(uid)) {
              groupCounts[gid] = (groupCounts[gid] ?? 0) + 1;
            }
          }
        } catch (_) {}
      }

      dmUnreadByUser
        ..clear()
        ..addAll(dmCounts);
      pendingFriendRequests = pendingFriends;
      pendingGroupInvitations = pendingInvites;
      _myGroupIds
        ..clear()
        ..addAll(groupIds);
      groupUnreadByGroup
        ..clear()
        ..addAll(groupCounts);
      notifyListeners();
    } catch (_) {
      // Silencieux hors-ligne : on conserve les compteurs courants.
    } finally {
      _refreshing = false;
    }
  }

  /// Met immédiatement à 0 le badge de conversation directe (sans attendre le réseau).
  void markDmRead(String otherUserId) {
    if (dmUnreadByUser.remove(otherUserId) != null) {
      notifyListeners();
    }
  }

  /// Met immédiatement à 0 le badge de groupe/projet (sans attendre le réseau).
  void markGroupRead(String groupId) {
    if (groupUnreadByGroup.remove(groupId) != null) {
      notifyListeners();
    }
  }
}
