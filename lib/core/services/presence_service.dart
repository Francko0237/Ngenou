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
  RealtimeChannel? _channel;
  String? _trackedUserId;
  bool _starting = false;

  Set<String> get onlineUserIds => Set.unmodifiable(_onlineUserIds);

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
    try {
      for (final entry in channel.presenceState()) {
        if (entry.key.isNotEmpty) {
          next.add(entry.key);
        }
        for (final p in entry.presences) {
          final uid = p.payload['user_id']?.toString();
          if (uid != null && uid.isNotEmpty) {
            next.add(uid);
          }
        }
      }
    } catch (_) {}

    if (next.length != _onlineUserIds.length ||
        !_onlineUserIds.containsAll(next)) {
      _onlineUserIds
        ..clear()
        ..addAll(next);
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

    if (_onlineUserIds.isNotEmpty) {
      _onlineUserIds.clear();
      notifyListeners();
    }
  }
}
