import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

/// Suit en temps réel les utilisateurs actuellement connectés via
/// Supabase Realtime Presence.
class PresenceService extends ChangeNotifier {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  static const String _channelName = 'ngenou_online_presence';

  final Set<String> _onlineUserIds = {};
  final Map<String, DateTime> _onlineSince = {};
  RealtimeChannel? _channel;
  String? _trackedUserId;
  bool _starting = false;

  Set<String> get onlineUserIds => Set.unmodifiable(_onlineUserIds);

  DateTime? onlineSince(String userId) => _onlineSince[userId];

  bool isOnline(String userId) =>
      userId.isNotEmpty && _onlineUserIds.contains(userId);

  Future<void> start() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null || uid.isEmpty) return;
    if (_starting) return;
    if (_channel != null && _trackedUserId == uid) return;

    _starting = true;
    try {
      if (_channel != null) {
        await stop();
      }
      _trackedUserId = uid;
      final channel = Supabase.instance.client.channel(
        _channelName,
        opts: RealtimeChannelConfig(key: uid),
      );
      _channel = channel;

      channel
          .onPresenceSync((_) => _syncFromChannel())
          .onPresenceJoin((_) => _syncFromChannel())
          .onPresenceLeave((_) => _syncFromChannel())
          .subscribe((status, [error]) async {
            if (status == RealtimeSubscribeStatus.subscribed) {
              try {
                await channel.track({
                  'user_id': uid,
                  'online_at': DateTime.now().toUtc().toIso8601String(),
                });
              } catch (_) {}
            }
          });
    } catch (_) {
      // Hors-ligne ou erreur réseau : ignorer silencieusement
    } finally {
      _starting = false;
    }
  }

  void _syncFromChannel() {
    final channel = _channel;
    if (channel == null) return;

    final next = <String>{};
    final nextSince = <String, DateTime>{};
    final nowUtc = DateTime.now().toUtc();
    try {
      for (final entry in channel.presenceState()) {
        final keyUid = entry.key;
        if (keyUid.isNotEmpty) {
          next.add(keyUid);
        }
        for (final p in entry.presences) {
          final uid = (p.payload['user_id']?.toString().isNotEmpty ?? false)
              ? p.payload['user_id'].toString()
              : keyUid;
          if (uid.isNotEmpty) {
            next.add(uid);
            final rawAt = p.payload['online_at']?.toString();
            final parsedAt = rawAt != null ? DateTime.tryParse(rawAt)?.toUtc() : null;
            final candidate = parsedAt ?? _onlineSince[uid] ?? nowUtc;
            final existing = nextSince[uid];
            if (existing == null || candidate.isBefore(existing)) {
              nextSince[uid] = candidate;
            }
          }
        }
      }
      for (final uid in next) {
        nextSince.putIfAbsent(uid, () => _onlineSince[uid] ?? nowUtc);
      }
    } catch (_) {}

    final idsChanged =
        next.length != _onlineUserIds.length ||
        !_onlineUserIds.containsAll(next);
    final sinceChanged =
        nextSince.length != _onlineSince.length ||
        nextSince.entries.any((e) => _onlineSince[e.key] != e.value);

    if (idsChanged || sinceChanged) {
      _onlineUserIds
        ..clear()
        ..addAll(next);
      _onlineSince
        ..clear()
        ..addAll(nextSince);
      notifyListeners();
    }
  }

  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    _trackedUserId = null;

    if (channel != null) {
      try {
        await channel.untrack();
      } catch (_) {}
      try {
        await Supabase.instance.client.removeChannel(channel);
      } catch (_) {}
    }

    if (_onlineUserIds.isNotEmpty || _onlineSince.isNotEmpty) {
      _onlineUserIds.clear();
      _onlineSince.clear();
      notifyListeners();
    }
  }
}
