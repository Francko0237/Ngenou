import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/call_models.dart';
import '../models/social_group.dart';
import 'auth_service.dart';
import 'chat_sound_service.dart';
import 'schedule_notification_service.dart';
import 'social_profile_service.dart';

/// Service ultra-léger de signalisation des appels audio et vidéo (Option 3).
///
/// - Tout le cycle de vie (création, sonnerie 20 s, appel manqué dans le tchat
///   et en notification, bannière entrante façon WhatsApp, invitation en direct
///   pour élargir un appel simple en conférence) reste 100 % natif dans Ngenou.
/// - Le moteur média WebRTC (lourd de ~16 Mo sur Android) est délégué à la page
///   web temps réel `https://www.ngenou.top/call/` — l'application reste ainsi
///   ultra-légère (~44 Mo Android, ~18 Mo Windows, ~20 Mo Linux).
class CallService extends ChangeNotifier {
  CallService._();
  static final CallService instance = CallService._();

  static const String webCallBaseUrl = 'https://www.ngenou.top/call/';
  static const Duration outgoingRingDuration = Duration(seconds: 20);
  static const Duration incomingRingDuration = Duration(seconds: 22);

  final SupabaseClient _client = Supabase.instance.client;

  RealtimeChannel? _incomingChannel;
  bool _started = false;
  IncomingCallInvite? _incomingCall;
  Timer? _ringTimer;
  Timer? _incomingTimeout;
  Timer? _outgoingRingTimer;
  Timer? _outgoingTimeout;

  CallRoom? _activeRoom;
  bool _activeVideo = false;
  final Map<String, CallParticipant> _participants = {};
  final Map<String, PublicProfile> _profileCache = {};
  final Map<String, CallRoom> _activeGroupCalls = {};

  RealtimeChannel? _roomDbChannel;
  bool _minimized = false;
  bool _joining = false;
  bool _webOpened = false;
  String? _statusMessage;
  String? _lastError;
  int _elapsedSeconds = 0;
  Timer? _durationTimer;
  bool _cleaningUp = false;

  // ── Getters ────────────────────────────────────────────────────────────────
  IncomingCallInvite? get incomingCall => _incomingCall;
  CallRoom? get activeRoom => _activeRoom;
  bool get hasActiveCall => _activeRoom != null;
  bool get minimized => _minimized;
  bool get joining => _joining;
  bool get webOpened => _webOpened;
  String? get statusMessage => _statusMessage;
  String? get lastError => _lastError;
  int get elapsedSeconds => _elapsedSeconds;

  List<CallParticipant> get participants => _participants.values.toList();

  List<CallParticipant> get visibleParticipants {
    final myUid = _myUid;
    return _participants.values
        .where(
          (p) =>
              p.userId != myUid &&
              (p.status == CallParticipantStatus.joined ||
                  p.status == CallParticipantStatus.ringing),
        )
        .toList();
  }

  PublicProfile? profileFor(String userId) =>
      _profileCache[userId] ?? _participants[userId]?.profile;

  CallRoom? activeCallForGroup(String groupId) => _activeGroupCalls[groupId];

  String get _myUid => AuthService.currentUser?.id ?? '';

  String get _myDisplayName {
    final meta = AuthService.currentUser?.userMetadata?['username']?.toString().trim();
    return (meta != null && meta.isNotEmpty) ? meta : 'Ngenou';
  }

  String get formattedDuration {
    final m = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void setMinimized(bool value) {
    if (_minimized == value) return;
    _minimized = value;
    notifyListeners();
  }

  Uri buildCallRoomUri(CallRoom room, {required bool video, String lang = 'fr'}) {
    final hash = [
      'room=${Uri.encodeQueryComponent(room.id)}',
      'video=${video ? '1' : '0'}',
      'uid=${Uri.encodeQueryComponent(_myUid)}',
      'name=${Uri.encodeQueryComponent(_myDisplayName)}',
      'title=${Uri.encodeQueryComponent(room.title ?? _myDisplayName)}',
      'lang=${Uri.encodeQueryComponent(lang)}',
    ].join('&');
    return Uri.parse('$webCallBaseUrl#$hash');
  }

  Future<bool> openActiveWebCall({String lang = 'fr'}) async {
    final room = _activeRoom;
    if (room == null) return false;
    final uri = buildCallRoomUri(room, video: _activeVideo, lang: lang);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (ok) {
        _webOpened = true;
        notifyListeners();
      }
      return ok;
    } catch (e) {
      debugPrint('CallService.openActiveWebCall error: $e');
      return false;
    }
  }

  // ── Global lifecycle ───────────────────────────────────────────────────────
  void start() {
    if (_started || !AuthService.isAuthenticated) return;
    _started = true;
    _subscribeIncoming();
  }

  void stop() {
    _started = false;
    _stopRingtone();
    _stopOutgoingRingback();
    _incomingCall = null;
    if (_incomingChannel != null) {
      try {
        _client.removeChannel(_incomingChannel!);
      } catch (_) {}
      _incomingChannel = null;
    }
    _activeGroupCalls.clear();
    unawaited(_teardownActiveRoom(markLeft: false));
    notifyListeners();
  }

  void _subscribeIncoming() {
    final uid = _myUid;
    if (uid.isEmpty) return;
    try {
      _incomingChannel?.unsubscribe();
      _incomingChannel = _client
          .channel('ngenou_calls_in_$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'call_participants',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) =>
                unawaited(_handleIncomingRow(payload.newRecord)),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'call_participants',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) {
              final row = payload.newRecord;
              final status = row['status']?.toString() ?? '';
              final roomId = row['room_id']?.toString() ?? '';
              if (status == 'ringing') {
                unawaited(_handleIncomingRow(row));
              } else if (_incomingCall?.room.id == roomId &&
                  status != 'ringing') {
                _clearIncoming();
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'call_rooms',
            callback: (payload) {
              final rec = payload.newRecord;
              if (rec.isEmpty) return;
              final room = CallRoom.fromJson(rec);
              if (room.groupId != null) {
                if (room.status == CallRoomStatus.ended) {
                  _activeGroupCalls.remove(room.groupId);
                } else {
                  _activeGroupCalls[room.groupId!] = room;
                }
                notifyListeners();
              }
              if (_incomingCall?.room.id == room.id &&
                  room.status == CallRoomStatus.ended) {
                _clearIncoming();
              }
            },
          )
          .subscribe();
    } catch (_) {}
  }

  Future<void> _handleIncomingRow(Map<String, dynamic> row) async {
    final status = row['status']?.toString() ?? '';
    if (status != 'ringing') return;
    final roomId = row['room_id']?.toString() ?? '';
    if (roomId.isEmpty || _activeRoom?.id == roomId || _activeRoom != null) {
      return;
    }
    if (_incomingCall?.room.id == roomId) return;

    try {
      final roomRow = await _client
          .from('call_rooms')
          .select('*')
          .eq('id', roomId)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      if (roomRow == null) return;
      final room = CallRoom.fromJson(roomRow);
      if (room.status == CallRoomStatus.ended) return;

      final inviterId = row['invited_by']?.toString() ?? room.createdBy;
      final caller = await _resolveProfile(inviterId);
      if (_activeRoom != null) return;

      _incomingCall = IncomingCallInvite(
        room: room,
        caller: caller,
        isEscalatedGroupInvite: room.isGroup && room.groupId == null,
      );
      _startRingtone();
      unawaited(
        ScheduleNotificationService.showTypedNotification(
          type: 'call_invite',
          title: room.isGroup && (room.title?.isNotEmpty ?? false)
              ? room.title!
              : caller.username,
          body: room.isVideo
              ? '${caller.username} vous appelle en vidéo…'
              : '${caller.username} vous appelle en audio…',
          dedupeKey: 'call_${room.id}',
          payload: jsonEncode({'__kind': 'call', 'room_id': room.id}),
        ),
      );
      _incomingTimeout?.cancel();
      _incomingTimeout = Timer(incomingRingDuration, () {
        if (_incomingCall?.room.id == roomId) {
          unawaited(declineIncomingCall(missed: true));
        }
      });
      notifyListeners();
    } catch (_) {}
  }

  void _startRingtone() {
    _stopRingtone();
    ChatSoundService.instance.playReceivedOutside();
    _ringTimer = Timer.periodic(const Duration(milliseconds: 2200), (_) {
      if (_incomingCall != null) {
        ChatSoundService.instance.playReceivedOutside();
      } else {
        _stopRingtone();
      }
    });
  }

  void _stopRingtone() {
    _ringTimer?.cancel();
    _ringTimer = null;
    _incomingTimeout?.cancel();
    _incomingTimeout = null;
  }

  void _startOutgoingRingback(String roomId) {
    _stopOutgoingRingback();
    ChatSoundService.instance.playSent();
    _outgoingRingTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (_activeRoom?.id == roomId && !_anyRemoteJoined) {
        ChatSoundService.instance.playSent();
      } else {
        _outgoingRingTimer?.cancel();
        _outgoingRingTimer = null;
      }
    });
    _outgoingTimeout = Timer(outgoingRingDuration, () {
      if (_activeRoom?.id == roomId && !_anyRemoteJoined) {
        unawaited(_handleOutgoingNoAnswer(roomId));
      }
    });
  }

  void _stopOutgoingRingback() {
    _outgoingRingTimer?.cancel();
    _outgoingRingTimer = null;
    _outgoingTimeout?.cancel();
    _outgoingTimeout = null;
  }

  bool get _anyRemoteJoined {
    final myUid = _myUid;
    return _participants.values.any(
      (p) => p.userId != myUid && p.status == CallParticipantStatus.joined,
    );
  }

  Future<void> _handleOutgoingNoAnswer(String roomId) async {
    _stopOutgoingRingback();
    if (_activeRoom?.id != roomId) return;
    _statusMessage = 'no_answer';
    ChatSoundService.instance.playWrong();
    notifyListeners();

    try {
      // Trigger DB automatiquement : notification missed_call + message call_log dans le tchat
      await _client
          .from('call_participants')
          .update({
            'status': 'missed',
            'left_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('room_id', roomId)
          .eq('status', 'ringing');
      await _client
          .from('call_rooms')
          .update({
            'status': 'ended',
            'ended_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', roomId);
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 1600));
    if (_activeRoom?.id == roomId) {
      await _teardownActiveRoom(markLeft: false);
    }
  }

  void _clearIncoming() {
    _stopRingtone();
    if (_incomingCall != null) {
      _incomingCall = null;
      notifyListeners();
    }
  }

  Future<PublicProfile> _resolveProfile(String userId) async {
    final cached = _profileCache[userId];
    if (cached != null) return cached;
    try {
      final row = await _client
          .from('public_profiles')
          .select('*')
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      if (row != null) {
        final p = PublicProfile.fromJson(row);
        _profileCache[userId] = p;
        return p;
      }
    } catch (_) {}
    final fallback = PublicProfile(id: userId, username: 'Ngenou');
    _profileCache[userId] = fallback;
    return fallback;
  }

  Future<CallRoom?> refreshActiveGroupCall(String groupId) async {
    try {
      final row = await _client
          .from('call_rooms')
          .select('*')
          .eq('group_id', groupId)
          .neq('status', 'ended')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      if (row == null) {
        _activeGroupCalls.remove(groupId);
      } else {
        _activeGroupCalls[groupId] = CallRoom.fromJson(row);
      }
      notifyListeners();
      return _activeGroupCalls[groupId];
    } catch (_) {
      return _activeGroupCalls[groupId];
    }
  }

  // ── Start / Join / Escalate ────────────────────────────────────────────────
  Future<bool> startDirectCall({
    required PublicProfile otherUser,
    required bool video,
  }) async {
    final uid = _myUid;
    if (uid.isEmpty || _activeRoom != null) return false;
    _profileCache[otherUser.id] = otherUser;
    _joining = true;
    _statusMessage = null;
    _lastError = null;
    notifyListeners();

    try {
      final roomRow = await _client
          .from('call_rooms')
          .insert({
            'kind': 'direct',
            'call_type': video ? 'video' : 'audio',
            'title': otherUser.username,
            'created_by': uid,
            'status': 'ringing',
          })
          .select('*')
          .single();

      final room = CallRoom.fromJson(roomRow);

      await _client.from('call_participants').insert([
        {
          'room_id': room.id,
          'user_id': uid,
          'invited_by': uid,
          'status': 'joined',
          'is_video_off': !video,
          'joined_at': DateTime.now().toUtc().toIso8601String(),
        },
        {
          'room_id': room.id,
          'user_id': otherUser.id,
          'invited_by': uid,
          'status': 'ringing',
          'is_video_off': !video,
        },
      ]);

      await _enterRoom(room, video: video, startRingback: true);
      return true;
    } catch (e) {
      _joining = false;
      _lastError = e.toString();
      _statusMessage = e.toString();
      debugPrint('CallService.startDirectCall error: $e');
      notifyListeners();
      return false;
    }
  }

  Future<bool> startOrJoinGroupCall({
    required SocialGroup group,
    required bool video,
    required List<String> memberIds,
  }) async {
    final uid = _myUid;
    if (uid.isEmpty) return false;
    if (_activeRoom != null) {
      if (_activeRoom!.groupId == group.id) {
        _minimized = false;
        notifyListeners();
        return true;
      }
      return false;
    }

    _joining = true;
    _statusMessage = null;
    _lastError = null;
    notifyListeners();

    try {
      final existing = await refreshActiveGroupCall(group.id);
      if (existing != null) {
        await _client.from('call_participants').upsert({
          'room_id': existing.id,
          'user_id': uid,
          'invited_by': existing.createdBy,
          'status': 'joined',
          'is_video_off': !video,
          'joined_at': DateTime.now().toUtc().toIso8601String(),
        });
        await _client
            .from('call_rooms')
            .update({'status': 'active'})
            .eq('id', existing.id);
        await _enterRoom(
          existing.copyWith(status: CallRoomStatus.active),
          video: video,
        );
        return true;
      }

      final roomRow = await _client
          .from('call_rooms')
          .insert({
            'kind': 'group',
            'call_type': video ? 'video' : 'audio',
            'group_id': group.id,
            'title': group.name,
            'created_by': uid,
            'status': 'active',
          })
          .select('*')
          .single();
      final room = CallRoom.fromJson(roomRow);
      _activeGroupCalls[group.id] = room;

      final uniqueTargets = memberIds
          .where((id) => id.isNotEmpty && id != uid)
          .toSet()
          .take(24)
          .toList();

      await _client.from('call_participants').insert([
        {
          'room_id': room.id,
          'user_id': uid,
          'invited_by': uid,
          'status': 'joined',
          'is_video_off': !video,
          'joined_at': DateTime.now().toUtc().toIso8601String(),
        },
        for (final targetId in uniqueTargets)
          {
            'room_id': room.id,
            'user_id': targetId,
            'invited_by': uid,
            'status': 'ringing',
            'is_video_off': !video,
          },
      ]);

      await _enterRoom(
        room,
        video: video,
        startRingback: uniqueTargets.isNotEmpty,
      );
      return true;
    } catch (e) {
      _joining = false;
      _lastError = e.toString();
      _statusMessage = e.toString();
      debugPrint('CallService.startOrJoinGroupCall error: $e');
      notifyListeners();
      return false;
    }
  }

  Future<bool> inviteUserToCurrentCall(PublicProfile user) async {
    final room = _activeRoom;
    final uid = _myUid;
    if (room == null || uid.isEmpty || user.id == uid) return false;

    final existing = _participants[user.id];
    if (existing != null &&
        (existing.status == CallParticipantStatus.joined ||
            existing.status == CallParticipantStatus.ringing)) {
      return true;
    }

    _profileCache[user.id] = user;
    try {
      await _client.from('call_participants').upsert({
        'room_id': room.id,
        'user_id': user.id,
        'invited_by': uid,
        'status': 'ringing',
        'is_video_off': !room.isVideo,
      });

      final activeCount = _participants.keys.toSet()..add(user.id)..add(uid);
      if (room.kind == CallRoomKind.direct && activeCount.length >= 3) {
        final upgraded = room.copyWith(kind: CallRoomKind.group);
        _activeRoom = upgraded;
        await _client
            .from('call_rooms')
            .update({'kind': 'group'})
            .eq('id', room.id);
      }

      _participants[user.id] = CallParticipant(
        roomId: room.id,
        userId: user.id,
        invitedBy: uid,
        status: CallParticipantStatus.ringing,
        profile: user,
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('CallService.inviteUserToCurrentCall error: $e');
      return false;
    }
  }

  Future<bool> acceptIncomingCall({bool? withVideo}) async {
    final invite = _incomingCall;
    final uid = _myUid;
    if (invite == null || uid.isEmpty) return false;
    final room = invite.room;
    final useVideo = withVideo ?? room.isVideo;
    _clearIncoming();

    _joining = true;
    notifyListeners();
    try {
      await _client.from('call_participants').upsert({
        'room_id': room.id,
        'user_id': uid,
        'invited_by': invite.caller.id,
        'status': 'joined',
        'is_video_off': !useVideo,
        'joined_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _client
          .from('call_rooms')
          .update({'status': 'active'})
          .eq('id', room.id);
      await _enterRoom(
        room.copyWith(status: CallRoomStatus.active),
        video: useVideo,
      );
      return true;
    } catch (e) {
      _joining = false;
      _lastError = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> declineIncomingCall({bool missed = false}) async {
    final invite = _incomingCall;
    final uid = _myUid;
    _clearIncoming();
    if (invite == null || uid.isEmpty) return;

    try {
      await _client
          .from('call_participants')
          .update({
            'status': missed ? 'missed' : 'declined',
            'left_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('room_id', invite.room.id)
          .eq('user_id', uid);

      if (!invite.room.isGroup) {
        final others = await _client
            .from('call_participants')
            .select('user_id, status')
            .eq('room_id', invite.room.id)
            .inFilter('status', ['ringing']);
        if ((others as List).isEmpty) {
          await _client
              .from('call_rooms')
              .update({
                'status': 'ended',
                'ended_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', invite.room.id);
        }
      }
    } catch (_) {}
  }

  Future<void> _enterRoom(
    CallRoom room, {
    required bool video,
    bool startRingback = false,
  }) async {
    _activeRoom = room;
    _activeVideo = video;
    _minimized = false;
    _webOpened = false;
    _elapsedSeconds = 0;
    _participants.clear();

    await _loadParticipants(room.id);
    _subscribeRoomDb(room.id);

    if (startRingback && !_anyRemoteJoined) {
      _startOutgoingRingback(room.id);
    }

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds++;
      notifyListeners();
    });

    _joining = false;
    // Ouvre automatiquement la salle média WebRTC temps réel dans le navigateur
    unawaited(openActiveWebCall());
    notifyListeners();
  }

  Future<void> _loadParticipants(String roomId) async {
    try {
      final rows = await _client
          .from('call_participants')
          .select('*')
          .eq('room_id', roomId)
          .timeout(const Duration(seconds: 5));
      for (final r in List<Map<String, dynamic>>.from(rows as List)) {
        final uid = r['user_id'].toString();
        final profile = await _resolveProfile(uid);
        _participants[uid] = CallParticipant.fromJson(r, profile: profile);
      }
    } catch (_) {}
  }

  void _subscribeRoomDb(String roomId) {
    _roomDbChannel?.unsubscribe();
    _roomDbChannel = _client
        .channel('call_room_db_$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'call_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: roomId,
          ),
          callback: (payload) =>
              unawaited(_handleParticipantDbChange(payload.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'call_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: roomId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row.isEmpty) return;
            final updated = CallRoom.fromJson(row);
            _activeRoom = updated;
            if (updated.status == CallRoomStatus.ended) {
              unawaited(_teardownActiveRoom(markLeft: false));
            } else {
              notifyListeners();
            }
          },
        )
        .subscribe();
  }

  Future<void> _handleParticipantDbChange(Map<String, dynamic> row) async {
    if (row.isEmpty || _activeRoom == null) return;
    final userId = row['user_id']?.toString() ?? '';
    if (userId.isEmpty) return;
    final profile = await _resolveProfile(userId);
    final updated = CallParticipant.fromJson(row, profile: profile);
    _participants[userId] = updated;

    if (userId != _myUid) {
      if (updated.status == CallParticipantStatus.joined) {
        _stopOutgoingRingback();
      } else if (updated.status == CallParticipantStatus.left ||
          updated.status == CallParticipantStatus.declined ||
          updated.status == CallParticipantStatus.missed) {
        if (_activeRoom != null &&
            !_activeRoom!.isGroup &&
            visibleParticipants.isEmpty) {
          await leaveOrEndCall();
          return;
        }
      }
    }
    notifyListeners();
  }

  Future<void> leaveOrEndCall() async {
    await _teardownActiveRoom(markLeft: true);
  }

  Future<void> _teardownActiveRoom({required bool markLeft}) async {
    if (_cleaningUp) return;
    final room = _activeRoom;
    if (room == null) return;
    _cleaningUp = true;

    _durationTimer?.cancel();
    _durationTimer = null;
    _stopOutgoingRingback();

    if (markLeft && _myUid.isNotEmpty) {
      try {
        await _client
            .from('call_participants')
            .update({
              'status': 'left',
              'left_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('room_id', room.id)
            .eq('user_id', _myUid);

        final remaining = await _client
            .from('call_participants')
            .select('user_id, status')
            .eq('room_id', room.id)
            .inFilter('status', ['joined', 'ringing']);
        if ((remaining as List).isEmpty) {
          await _client
              .from('call_rooms')
              .update({
                'status': 'ended',
                'ended_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', room.id);
          if (room.groupId != null) {
            _activeGroupCalls.remove(room.groupId);
          }
        }
      } catch (_) {}
    }

    if (_roomDbChannel != null) {
      try {
        _client.removeChannel(_roomDbChannel!);
      } catch (_) {}
      _roomDbChannel = null;
    }

    _activeRoom = null;
    _participants.clear();
    _minimized = false;
    _joining = false;
    _webOpened = false;
    _statusMessage = null;
    _elapsedSeconds = 0;
    _cleaningUp = false;

    if (markLeft) {
      ChatSoundService.instance.playRecordStop();
    }
    notifyListeners();
  }
}
