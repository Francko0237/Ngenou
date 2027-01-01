import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/social_profile_service.dart';

enum CallRoomKind { direct, group }

enum CallMediaType { audio, video }

enum CallRoomStatus { ringing, active, ended }

enum CallParticipantStatus { ringing, joined, declined, missed, left }

CallRoomKind _parseKind(String? v) =>
    v == 'group' ? CallRoomKind.group : CallRoomKind.direct;

CallMediaType _parseMedia(String? v) =>
    v == 'video' ? CallMediaType.video : CallMediaType.audio;

CallRoomStatus _parseRoomStatus(String? v) => switch (v) {
  'active' => CallRoomStatus.active,
  'ended' => CallRoomStatus.ended,
  _ => CallRoomStatus.ringing,
};

CallParticipantStatus _parseParticipantStatus(String? v) => switch (v) {
  'joined' => CallParticipantStatus.joined,
  'declined' => CallParticipantStatus.declined,
  'missed' => CallParticipantStatus.missed,
  'left' => CallParticipantStatus.left,
  _ => CallParticipantStatus.ringing,
};

class CallRoom {
  final String id;
  final CallRoomKind kind;
  final CallMediaType callType;
  final String? groupId;
  final String? title;
  final String createdBy;
  final CallRoomStatus status;
  final DateTime createdAt;
  final DateTime? endedAt;

  const CallRoom({
    required this.id,
    required this.kind,
    required this.callType,
    this.groupId,
    this.title,
    required this.createdBy,
    required this.status,
    required this.createdAt,
    this.endedAt,
  });

  bool get isVideo => callType == CallMediaType.video;
  bool get isGroup => kind == CallRoomKind.group || groupId != null;

  factory CallRoom.fromJson(Map<String, dynamic> json) => CallRoom(
    id: json['id'].toString(),
    kind: _parseKind(json['kind']?.toString()),
    callType: _parseMedia(json['call_type']?.toString()),
    groupId: json['group_id']?.toString(),
    title: json['title']?.toString(),
    createdBy: json['created_by']?.toString() ?? '',
    status: _parseRoomStatus(json['status']?.toString()),
    createdAt:
        DateTime.tryParse(json['created_at']?.toString() ?? '') ??
        DateTime.now(),
    endedAt: json['ended_at'] != null
        ? DateTime.tryParse(json['ended_at'].toString())
        : null,
  );

  CallRoom copyWith({
    CallRoomKind? kind,
    CallMediaType? callType,
    String? title,
    CallRoomStatus? status,
    DateTime? endedAt,
  }) => CallRoom(
    id: id,
    kind: kind ?? this.kind,
    callType: callType ?? this.callType,
    groupId: groupId,
    title: title ?? this.title,
    createdBy: createdBy,
    status: status ?? this.status,
    createdAt: createdAt,
    endedAt: endedAt ?? this.endedAt,
  );
}

class CallParticipant {
  final String roomId;
  final String userId;
  final String? invitedBy;
  final CallParticipantStatus status;
  final bool isMuted;
  final bool isVideoOff;
  final PublicProfile? profile;

  const CallParticipant({
    required this.roomId,
    required this.userId,
    this.invitedBy,
    required this.status,
    this.isMuted = false,
    this.isVideoOff = false,
    this.profile,
  });

  factory CallParticipant.fromJson(
    Map<String, dynamic> json, {
    PublicProfile? profile,
  }) => CallParticipant(
    roomId: json['room_id'].toString(),
    userId: json['user_id'].toString(),
    invitedBy: json['invited_by']?.toString(),
    status: _parseParticipantStatus(json['status']?.toString()),
    isMuted: json['is_muted'] as bool? ?? false,
    isVideoOff: json['is_video_off'] as bool? ?? false,
    profile: profile,
  );

  CallParticipant copyWith({
    CallParticipantStatus? status,
    bool? isMuted,
    bool? isVideoOff,
    PublicProfile? profile,
  }) => CallParticipant(
    roomId: roomId,
    userId: userId,
    invitedBy: invitedBy,
    status: status ?? this.status,
    isMuted: isMuted ?? this.isMuted,
    isVideoOff: isVideoOff ?? this.isVideoOff,
    profile: profile ?? this.profile,
  );
}

class IncomingCallInvite {
  final CallRoom room;
  final PublicProfile caller;
  final bool isEscalatedGroupInvite;

  const IncomingCallInvite({
    required this.room,
    required this.caller,
    this.isEscalatedGroupInvite = false,
  });
}

class RemotePeerSession {
  final String userId;
  RTCPeerConnection? peerConnection;
  RTCVideoRenderer? renderer;
  MediaStream? remoteStream;
  bool rendererReady = false;
  bool remoteDescriptionSet = false;
  final List<RTCIceCandidate> pendingCandidates = [];
  bool hasVideoTrack = false;
  String connectionState = 'connecting';

  RemotePeerSession({required this.userId});

  Future<void> dispose() async {
    try {
      await peerConnection?.close();
    } catch (_) {}
    peerConnection = null;
    try {
      if (rendererReady && renderer != null) {
        renderer!.srcObject = null;
        await renderer!.dispose();
      }
    } catch (_) {}
    renderer = null;
    rendererReady = false;
    remoteStream = null;
    pendingCandidates.clear();
  }
}
