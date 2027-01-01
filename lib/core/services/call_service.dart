import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/call_models.dart';
import '../models/social_group.dart';
import 'auth_service.dart';
import 'chat_sound_service.dart';
import 'schedule_notification_service.dart';
import 'social_profile_service.dart';

/// Service centralisé des appels audio et vidéo (1-à-1, groupe et escalade).
///
/// Architecture :
/// - Signalisation temps réel via Supabase Realtime (`call_rooms`,
///   `call_participants` + canal Broadcast `call_signal:<room_id>`).
/// - Médias WebRTC mesh multi-participants via `flutter_webrtc`
///   (Android, Windows, Linux, iOS, macOS, Web).
/// - STUN Cloudflare gratuit et illimité (`stun.cloudflare.com:3478`) +
///   Google STUN en secours. Prêt pour l'ajout d'un relais Cloudflare TURN
///   via [configureExtraIceServers] sans changer l'UI.
class CallService extends ChangeNotifier {
  CallService._();
  static final CallService instance = CallService._();

  final SupabaseClient _client = Supabase.instance.client;

  static final List<Map<String, dynamic>> _defaultIceServers = [
    {'urls': 'stun:stun.cloudflare.com:3478'},
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
  ];

  List<Map<String, dynamic>> _extraIceServers = const [];

  /// Permet d'injecter ultérieurement des serveurs TURN (ex: Cloudflare Realtime TURN).
  void configureExtraIceServers(List<Map<String, dynamic>> servers) {
    _extraIceServers = List<Map<String, dynamic>>.from(servers);
  }

  Map<String, dynamic> get _rtcConfig => {
    'iceServers': [..._defaultIceServers, ..._extraIceServers],
    'sdpSemantics': 'unified-plan',
  };

  // ── Global incoming listener ───────────────────────────────────────────────
  RealtimeChannel? _incomingChannel;
  bool _started = false;
  IncomingCallInvite? _incomingCall;
  Timer? _ringTimer;
  Timer? _incomingTimeout;
  Timer? _outgoingRingTimer;
  Timer? _outgoingTimeout;
  Timer? _peerReadyTimer;
  static const Duration outgoingRingDuration = Duration(seconds: 20);
  static const Duration incomingRingDuration = Duration(seconds: 22);

  // ── Active call state ──────────────────────────────────────────────────────
  CallRoom? _activeRoom;
  final Map<String, CallParticipant> _participants = {};
  final Map<String, RemotePeerSession> _peers = {};
  final Map<String, PublicProfile> _profileCache = {};
  final Map<String, CallRoom> _activeGroupCalls = {};

  RealtimeChannel? _roomDbChannel;
  RealtimeChannel? _signalChannel;
  MediaStream? _localStream;
  RTCVideoRenderer? _localRenderer;
  bool _localRendererReady = false;

  bool _isMuted = false;
  bool _isVideoOff = false;
  bool _isSpeakerOn = true;
  bool _minimized = false;
  bool _joining = false;
  bool _hasLocalVideo = false;
  String? _statusMessage;
  String? _lastError;
  int _elapsedSeconds = 0;
  Timer? _durationTimer;
  bool _cleaningUp = false;

  // ── Public getters ─────────────────────────────────────────────────────────
  IncomingCallInvite? get incomingCall => _incomingCall;
  CallRoom? get activeRoom => _activeRoom;
  bool get hasActiveCall => _activeRoom != null;
  bool get isMuted => _isMuted;
  bool get isVideoOff => _isVideoOff;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get minimized => _minimized;
  bool get joining => _joining;
  bool get hasLocalVideo => _hasLocalVideo;
  String? get statusMessage => _statusMessage;
  String? get lastError => _lastError;
  int get elapsedSeconds => _elapsedSeconds;
  RTCVideoRenderer? get localRenderer =>
      _localRendererReady ? _localRenderer : null;

  bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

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

  RemotePeerSession? peerSessionFor(String userId) => _peers[userId];

  PublicProfile? profileFor(String userId) =>
      _profileCache[userId] ?? _participants[userId]?.profile;

  CallRoom? activeCallForGroup(String groupId) => _activeGroupCalls[groupId];

  String get _myUid => AuthService.currentUser?.id ?? '';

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

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  void start() {
    if (_started || !AuthService.isAuthenticated) return;
    _started = true;
    _subscribeIncoming();
  }

  void stop() {
    _started = false;
    _stopRingtone();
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
    if (roomId.isEmpty) return;
    if (_activeRoom?.id == roomId) return;

    // Ignore if already in another active call (could add busy handling later)
    if (_activeRoom != null) return;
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

      final inviterId =
          row['invited_by']?.toString() ?? room.createdBy;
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
          payload: jsonEncode({
            '__kind': 'call',
            'room_id': room.id,
          }),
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

  // ── Public room discovery (for groups) ─────────────────────────────────────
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

  // ── Starting calls ─────────────────────────────────────────────────────────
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
        await _enterRoom(existing.copyWith(status: CallRoomStatus.active), video: video);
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

      await _enterRoom(room, video: video, startRingback: uniqueTargets.isNotEmpty);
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

  /// Invite une personne dans l'appel en cours (escalade automatiquement
  /// un appel 1-à-1 en appel multi-participants sans couper la conversation).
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

      // Upgrade direct call to group call when a 3rd person is invited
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
        isVideoOff: !room.isVideo,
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
      await _enterRoom(room.copyWith(status: CallRoomStatus.active), video: useVideo);
      return true;
    } catch (e) {
      _joining = false;
      _statusMessage = e.toString();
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

  // ── Enter / setup room ─────────────────────────────────────────────────────
  Future<void> _enterRoom(
    CallRoom room, {
    required bool video,
    bool startRingback = false,
  }) async {
    _activeRoom = room;
    _minimized = false;
    _isMuted = false;
    _isVideoOff = !video;
    _isSpeakerOn = video || !isMobilePlatform;
    _elapsedSeconds = 0;
    _participants.clear();

    await _initLocalMedia(wantVideo: video);
    await _loadParticipants(room.id);
    _subscribeRoomDb(room.id);
    _subscribeSignalChannel(room.id);

    if (startRingback && !_anyRemoteJoined) {
      _startOutgoingRingback(room.id);
    }

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds++;
      notifyListeners();
    });

    if (isMobilePlatform) {
      try {
        await Helper.setSpeakerphoneOn(_isSpeakerOn);
      } catch (_) {}
    }

    _joining = false;
    if (!startRingback) {
      ChatSoundService.instance.playRecordStart();
    }
    notifyListeners();
  }

  Future<void> _initLocalMedia({required bool wantVideo}) async {
    _hasLocalVideo = false;
    try {
      _localRenderer ??= RTCVideoRenderer();
      if (!_localRendererReady) {
        await _localRenderer!.initialize();
        _localRendererReady = true;
      }
    } catch (_) {}

    final videoConstraints = wantVideo
        ? {
            'facingMode': 'user',
            'width': {'ideal': 640},
            'height': {'ideal': 480},
            'frameRate': {'ideal': 24},
          }
        : false;

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': videoConstraints,
      });
      _hasLocalVideo =
          wantVideo && (_localStream?.getVideoTracks().isNotEmpty ?? false);
      if (_localRendererReady && _localRenderer != null) {
        _localRenderer!.srcObject = _localStream;
      }
      return;
    } catch (_) {
      // Fallback: if webcam missing or denied, try audio-only
      if (wantVideo) {
        try {
          _localStream = await navigator.mediaDevices.getUserMedia({
            'audio': true,
            'video': false,
          });
          _isVideoOff = true;
          _hasLocalVideo = false;
          _statusMessage = 'no_camera';
          if (_localRendererReady && _localRenderer != null) {
            _localRenderer!.srcObject = _localStream;
          }
          return;
        } catch (_) {}
      }
      _isMuted = true;
      _isVideoOff = true;
      _statusMessage = 'no_media';
    }
  }

  Future<void> _loadParticipants(String roomId) async {
    try {
      final rows = await _client
          .from('call_participants')
          .select('*')
          .eq('room_id', roomId)
          .timeout(const Duration(seconds: 5));
      final list = List<Map<String, dynamic>>.from(rows as List);
      for (final r in list) {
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
        await _closePeer(userId);
        // For direct calls, automatically end if the only peer declined/left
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

  // ── WebRTC Mesh Signaling ──────────────────────────────────────────────────
  void _subscribeSignalChannel(String roomId) {
    _peerReadyTimer?.cancel();
    _signalChannel?.unsubscribe();
    _signalChannel = _client
        .channel(
          'call_signal:$roomId',
          opts: const RealtimeChannelConfig(self: false),
        )
        .onBroadcast(
          event: 'signal',
          callback: (payload) => unawaited(_handleSignal(payload)),
        )
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(_sendSignal(type: 'peer_ready'));
            int attempts = 0;
            _peerReadyTimer?.cancel();
            _peerReadyTimer = Timer.periodic(
              const Duration(milliseconds: 1500),
              (timer) {
                attempts++;
                if (_activeRoom?.id != roomId || attempts > 8) {
                  timer.cancel();
                  return;
                }
                final hasConnectedPeer = _peers.values.any(
                  (p) => p.connectionState == 'connected',
                );
                if (!hasConnectedPeer) {
                  unawaited(_sendSignal(type: 'peer_ready'));
                }
              },
            );
          }
        });
  }

  Future<void> _sendSignal({
    required String type,
    String? to,
    Map<String, dynamic>? data,
  }) async {
    final ch = _signalChannel;
    if (ch == null || _myUid.isEmpty) return;
    try {
      // IMPORTANT: Never use reserved keys 'type' or 'event' in Supabase Broadcast payload!
      // realtime_client overwrites payload['type'] = 'broadcast' before sending.
      await ch.sendBroadcastMessage(
        event: 'signal',
        payload: {
          'sig': type,
          'from': _myUid,
          if (to != null) 'to': to,
          if (data != null) 'data': data,
        },
      );
      debugPrint('📞 [CALL TX] sig=$type to=${to ?? "all"}');
    } catch (e) {
      debugPrint('📞 [CALL TX ERR] sig=$type err=$e');
    }
  }

  Future<void> _handleSignal(Map<String, dynamic> rawPayload) async {
    if (_activeRoom == null) return;
    final payload = (rawPayload['sig'] == null && rawPayload['payload'] is Map)
        ? Map<String, dynamic>.from(rawPayload['payload'] as Map)
        : rawPayload;
    final sig = (payload['sig'] ?? payload['signal_type'])?.toString() ?? '';
    final from = payload['from']?.toString() ?? '';
    final to = payload['to']?.toString();
    if (sig.isEmpty || from.isEmpty || from == _myUid) return;
    if (to != null && to != _myUid) return;

    debugPrint('📞 [CALL RX] sig=$sig from=$from');

    final data = payload['data'] is Map
        ? Map<String, dynamic>.from(payload['data'] as Map)
        : <String, dynamic>{};

    switch (sig) {
      case 'peer_ready':
        final existing = _participants[from];
        if (existing == null) {
          final prof = await _resolveProfile(from);
          _participants[from] = CallParticipant(
            roomId: _activeRoom!.id,
            userId: from,
            status: CallParticipantStatus.joined,
            profile: prof,
          );
        }
        // Always share current media state right away
        unawaited(
          _sendSignal(
            type: 'media_state',
            to: from,
            data: {'muted': _isMuted, 'video_off': _isVideoOff},
          ),
        );
        // Glare-free deterministic offer rule (don't spam offers if already negotiating/connected)
        if (_myUid.compareTo(from) < 0) {
          final existingPeer = _peers[from];
          final alreadyConnected =
              existingPeer?.connectionState == 'connected' ||
              existingPeer?.remoteDescriptionSet == true;
          if (!alreadyConnected) {
            await _createAndSendOffer(from);
          }
        } else {
          // Respond with peer_ready_ack so smaller UID sends offer if it missed ours
          await _sendSignal(type: 'peer_ready_ack', to: from);
        }
        notifyListeners();
        break;
      case 'peer_ready_ack':
        if (_myUid.compareTo(from) < 0) {
          final existingPeer = _peers[from];
          if (existingPeer == null ||
              (existingPeer.connectionState != 'connected' &&
                  !existingPeer.remoteDescriptionSet)) {
            await _createAndSendOffer(from);
          }
        }
        break;
      case 'sdp_offer':
        await _handleOffer(from, data);
        break;
      case 'sdp_answer':
        await _handleAnswer(from, data);
        break;
      case 'ice_candidate':
        await _handleIceCandidate(from, data);
        break;
      case 'media_state':
        final p = _participants[from];
        if (p != null) {
          _participants[from] = p.copyWith(
            isMuted: data['muted'] as bool? ?? p.isMuted,
            isVideoOff: data['video_off'] as bool? ?? p.isVideoOff,
          );
          notifyListeners();
        }
        break;
      case 'peer_left':
        await _closePeer(from);
        notifyListeners();
        break;
    }
  }

  Future<RemotePeerSession> _ensurePeer(String remoteUid) async {
    final existing = _peers[remoteUid];
    if (existing != null && existing.peerConnection != null) {
      return existing;
    }

    final session = existing ?? RemotePeerSession(userId: remoteUid);
    _peers[remoteUid] = session;

    final renderer = RTCVideoRenderer();
    try {
      await renderer.initialize();
      session.renderer = renderer;
      session.rendererReady = true;
    } catch (_) {}

    final pc = await createPeerConnection(_rtcConfig);
    session.peerConnection = pc;

    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate == null) return;
      unawaited(
        _sendSignal(
          type: 'ice_candidate',
          to: remoteUid,
          data: {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        ),
      );
    };

    pc.onTrack = (RTCTrackEvent event) async {
      debugPrint('📞 [CALL TRACK] from=$remoteUid kind=${event.track.kind} streams=${event.streams.length}');
      if (event.streams.isNotEmpty) {
        session.remoteStream = event.streams.first;
      } else {
        session.remoteStream ??= await createLocalMediaStream('remote_$remoteUid');
        await session.remoteStream!.addTrack(event.track);
      }
      if (session.rendererReady && session.renderer != null) {
        session.renderer!.srcObject = session.remoteStream;
      }
      if (event.track.kind == 'video') {
        session.hasVideoTrack = true;
        final existingP = _participants[remoteUid];
        if (existingP != null && existingP.isVideoOff) {
          _participants[remoteUid] = existingP.copyWith(isVideoOff: false);
        }
        event.track.onUnMute = () {
          session.hasVideoTrack = true;
          final p = _participants[remoteUid];
          if (p != null) {
            _participants[remoteUid] = p.copyWith(isVideoOff: false);
          }
          notifyListeners();
        };
      }
      notifyListeners();
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('📞 [CALL STATE] peer=$remoteUid state=${state.name}');
      session.connectionState = state.name;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        try {
          pc.restartIce();
        } catch (_) {}
      }
      notifyListeners();
    };

    return session;
  }

  Future<void> _createAndSendOffer(String remoteUid) async {
    try {
      final session = await _ensurePeer(remoteUid);
      final pc = session.peerConnection!;
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': true,
      });
      await pc.setLocalDescription(offer);
      await _sendSignal(
        type: 'sdp_offer',
        to: remoteUid,
        data: {'sdp': offer.sdp, 'type': offer.type},
      );
    } catch (_) {}
  }

  Future<void> _handleOffer(String remoteUid, Map<String, dynamic> data) async {
    final sdp = data['sdp']?.toString();
    final type = data['type']?.toString() ?? 'offer';
    if (sdp == null) return;
    try {
      final session = await _ensurePeer(remoteUid);
      final pc = session.peerConnection!;
      await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
      session.remoteDescriptionSet = true;
      await _flushCandidates(session);

      final answer = await pc.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': true,
      });
      await pc.setLocalDescription(answer);
      await _sendSignal(
        type: 'sdp_answer',
        to: remoteUid,
        data: {'sdp': answer.sdp, 'type': answer.type},
      );
    } catch (_) {}
  }

  Future<void> _handleAnswer(String remoteUid, Map<String, dynamic> data) async {
    final session = _peers[remoteUid];
    final pc = session?.peerConnection;
    final sdp = data['sdp']?.toString();
    final type = data['type']?.toString() ?? 'answer';
    if (session == null || pc == null || sdp == null) return;
    try {
      await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
      session.remoteDescriptionSet = true;
      await _flushCandidates(session);
    } catch (_) {}
  }

  Future<void> _handleIceCandidate(
    String remoteUid,
    Map<String, dynamic> data,
  ) async {
    final candidateStr = data['candidate']?.toString();
    if (candidateStr == null) return;
    final candidate = RTCIceCandidate(
      candidateStr,
      data['sdpMid']?.toString(),
      data['sdpMLineIndex'] is int
          ? data['sdpMLineIndex'] as int
          : int.tryParse(data['sdpMLineIndex']?.toString() ?? ''),
    );
    final session = await _ensurePeer(remoteUid);
    if (session.remoteDescriptionSet && session.peerConnection != null) {
      try {
        await session.peerConnection!.addCandidate(candidate);
      } catch (_) {}
    } else {
      session.pendingCandidates.add(candidate);
    }
  }

  Future<void> _flushCandidates(RemotePeerSession session) async {
    final pc = session.peerConnection;
    if (pc == null) return;
    final list = List<RTCIceCandidate>.from(session.pendingCandidates);
    session.pendingCandidates.clear();
    for (final c in list) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> _closePeer(String remoteUid) async {
    final session = _peers.remove(remoteUid);
    if (session != null) {
      await session.dispose();
    }
  }

  // ── Media controls ─────────────────────────────────────────────────────────
  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    final audioTracks = _localStream?.getAudioTracks() ?? [];
    for (final t in audioTracks) {
      t.enabled = !_isMuted;
    }
    notifyListeners();
    await _syncMyMediaState();
  }

  Future<void> toggleVideo() async {
    final nextOff = !_isVideoOff;
    if (!nextOff && !_hasLocalVideo) {
      // Dynamic upgrade from audio call to video call
      try {
        final camStream = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'facingMode': 'user',
            'width': {'ideal': 640},
            'height': {'ideal': 480},
            'frameRate': {'ideal': 24},
          },
        });
        final videoTracks = camStream.getVideoTracks();
        if (videoTracks.isNotEmpty) {
          final vTrack = videoTracks.first;
          _localStream ??= camStream;
          if (_localStream != camStream) {
            await _localStream!.addTrack(vTrack);
          }
          _hasLocalVideo = true;
          if (_localRendererReady && _localRenderer != null) {
            _localRenderer!.srcObject = _localStream;
          }
          // Renegotiate with active peers
          for (final entry in _peers.entries) {
            final pc = entry.value.peerConnection;
            if (pc != null) {
              await pc.addTrack(vTrack, _localStream!);
              await _createAndSendOffer(entry.key);
            }
          }
        }
      } catch (_) {
        _statusMessage = 'no_camera';
        notifyListeners();
        return;
      }
    }

    _isVideoOff = nextOff;
    final videoTracks = _localStream?.getVideoTracks() ?? [];
    for (final t in videoTracks) {
      t.enabled = !_isVideoOff;
    }
    notifyListeners();
    await _syncMyMediaState();
  }

  Future<void> switchCamera() async {
    final vTracks = _localStream?.getVideoTracks() ?? [];
    if (vTracks.isEmpty) return;
    try {
      await Helper.switchCamera(vTracks.first);
    } catch (_) {}
  }

  Future<void> toggleSpeaker() async {
    _isSpeakerOn = !_isSpeakerOn;
    if (isMobilePlatform) {
      try {
        await Helper.setSpeakerphoneOn(_isSpeakerOn);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _syncMyMediaState() async {
    final room = _activeRoom;
    if (room == null || _myUid.isEmpty) return;
    unawaited(
      _sendSignal(
        type: 'media_state',
        data: {'muted': _isMuted, 'video_off': _isVideoOff},
      ),
    );
    try {
      await _client
          .from('call_participants')
          .update({'is_muted': _isMuted, 'is_video_off': _isVideoOff})
          .eq('room_id', room.id)
          .eq('user_id', _myUid);
    } catch (_) {}
  }

  // ── Leave / End ────────────────────────────────────────────────────────────
  Future<void> leaveOrEndCall() async {
    await _teardownActiveRoom(markLeft: true);
  }

  Future<void> _teardownActiveRoom({required bool markLeft}) async {
    if (_cleaningUp) return;
    final room = _activeRoom;
    if (room == null && _peers.isEmpty && _localStream == null) return;
    _cleaningUp = true;

    _durationTimer?.cancel();
    _durationTimer = null;
    _peerReadyTimer?.cancel();
    _peerReadyTimer = null;
    _stopOutgoingRingback();

    if (room != null && markLeft && _myUid.isNotEmpty) {
      unawaited(_sendSignal(type: 'peer_left'));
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

    if (_signalChannel != null) {
      try {
        _client.removeChannel(_signalChannel!);
      } catch (_) {}
      _signalChannel = null;
    }
    if (_roomDbChannel != null) {
      try {
        _client.removeChannel(_roomDbChannel!);
      } catch (_) {}
      _roomDbChannel = null;
    }

    final peerKeys = _peers.keys.toList();
    for (final k in peerKeys) {
      await _closePeer(k);
    }

    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;
    _hasLocalVideo = false;

    try {
      if (_localRendererReady && _localRenderer != null) {
        _localRenderer!.srcObject = null;
        await _localRenderer!.dispose();
      }
    } catch (_) {}
    _localRenderer = null;
    _localRendererReady = false;

    _activeRoom = null;
    _participants.clear();
    _minimized = false;
    _joining = false;
    _statusMessage = null;
    _elapsedSeconds = 0;
    _cleaningUp = false;

    if (markLeft) {
      ChatSoundService.instance.playRecordStop();
    }
    notifyListeners();
  }
}
