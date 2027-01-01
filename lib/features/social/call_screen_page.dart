import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/call_models.dart';
import '../../core/services/call_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/user_avatar.dart';

/// Écran d'appel audio et vidéo adaptatif (1-à-1, groupe et multi-participants).
/// Permet aussi d'inviter un ami à tout moment pendant un appel simple pour
/// l'élargir en conférence sans raccrocher.
class CallScreenPage extends StatefulWidget {
  const CallScreenPage({super.key});

  @override
  State<CallScreenPage> createState() => _CallScreenPageState();
}

class _CallScreenPageState extends State<CallScreenPage> {
  final CallService _calls = CallService.instance;
  bool _popping = false;

  @override
  void initState() {
    super.initState();
    _calls.setMinimized(false);
    _calls.addListener(_onCallChanged);
  }

  @override
  void dispose() {
    _calls.removeListener(_onCallChanged);
    super.dispose();
  }

  void _onCallChanged() {
    if (!mounted) return;
    if (!_calls.hasActiveCall && !_calls.joining && !_popping) {
      _popping = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return;
    }
    setState(() {});
  }

  void _minimize() {
    _calls.setMinimized(true);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _hangUp() async {
    await _calls.leaveOrEndCall();
  }

  Future<void> _openInviteSheet() async {
    final excludedIds = _calls.participants
        .where(
          (p) =>
              p.status == CallParticipantStatus.joined ||
              p.status == CallParticipantStatus.ringing,
        )
        .map((p) => p.userId)
        .toSet();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _InviteToCallSheet(
        excludedUserIds: excludedIds,
        onInvite: (user) async {
          final ok = await _calls.inviteUserToCurrentCall(user);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? context.tRead('calls.invited_snack', {
                        'name': user.username,
                      })
                    : context.tRead('calls.invite_failed'),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final room = _calls.activeRoom;
    final peers = _calls.visibleParticipants;
    final isVideoRoom = room?.isVideo ?? false;
    final showLocalPip =
        _calls.hasLocalVideo && !_calls.isVideoOff && _calls.localRenderer != null;

    final title = (room?.title?.trim().isNotEmpty ?? false)
        ? room!.title!.trim()
        : (peers.isNotEmpty
              ? (peers.first.profile?.username ?? context.t('calls.title'))
              : context.t('calls.title'));

    final statusText = _calls.statusMessage == 'no_answer'
        ? context.t('calls.no_answer')
        : (_calls.joining
              ? context.t('calls.connecting')
              : (peers.any((p) => p.status == CallParticipantStatus.joined)
                    ? _calls.formattedDuration
                    : context.t('calls.ringing')));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _minimize();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B1220),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 760;

              return Stack(
                children: [
                  // ── Main stage ──────────────────────────────────────────────
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 76, 16, 108),
                      child: _buildStage(
                        peers: peers,
                        isWide: isWide,
                        isVideoRoom: isVideoRoom,
                      ),
                    ),
                  ),

                  // ── Top bar ─────────────────────────────────────────────────
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.65),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: context.t('calls.minimize'),
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                            onPressed: _minimize,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: peers.any(
                                          (p) =>
                                              p.status ==
                                              CallParticipantStatus.joined,
                                        )
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFF59E0B),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      peers.length > 1
                                          ? '$statusText · ${peers.length + 1} ${context.t('calls.participants')}'
                                          : statusText,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (room != null)
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white.withValues(alpha: 0.14),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              onPressed: _openInviteSheet,
                              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                              label: Text(
                                context.t('calls.invite'),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ── Local video PiP (1-to-1 / multi-party) ──────────────────
                  if (showLocalPip)
                    Positioned(
                      right: isWide ? 28 : 18,
                      bottom: 112,
                      width: isWide ? 186 : 112,
                      height: isWide ? 128 : 156,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: RTCVideoView(
                            _calls.localRenderer!,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                          ),
                        ),
                      ),
                    ),

                  // ── Media warning chip (missing webcam / mic) ───────────────
                  if (_calls.statusMessage == 'no_camera' ||
                      _calls.statusMessage == 'no_media')
                    Positioned(
                      top: 76,
                      left: 16,
                      right: 16,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            _calls.statusMessage == 'no_camera'
                                ? context.t('calls.no_camera_hint')
                                : context.t('calls.no_media_hint'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // ── Bottom control dock ─────────────────────────────────────
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 20,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF162033).withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.38),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _CallControlBtn(
                                icon: _calls.isMuted
                                    ? Icons.mic_off_rounded
                                    : Icons.mic_rounded,
                                active: !_calls.isMuted,
                                tooltip: _calls.isMuted
                                    ? context.t('calls.unmute')
                                    : context.t('calls.mute'),
                                onTap: _calls.toggleMute,
                              ),
                              const SizedBox(width: 10),
                              _CallControlBtn(
                                icon: _calls.isVideoOff
                                    ? Icons.videocam_off_rounded
                                    : Icons.videocam_rounded,
                                active: !_calls.isVideoOff,
                                tooltip: _calls.isVideoOff
                                    ? context.t('calls.camera_on')
                                    : context.t('calls.camera_off'),
                                onTap: _calls.toggleVideo,
                              ),
                              if (_calls.isMobilePlatform &&
                                  !_calls.isVideoOff &&
                                  _calls.hasLocalVideo) ...[
                                const SizedBox(width: 10),
                                _CallControlBtn(
                                  icon: Icons.cameraswitch_rounded,
                                  active: true,
                                  tooltip: context.t('calls.switch_camera'),
                                  onTap: _calls.switchCamera,
                                ),
                              ],
                              if (_calls.isMobilePlatform) ...[
                                const SizedBox(width: 10),
                                _CallControlBtn(
                                  icon: _calls.isSpeakerOn
                                      ? Icons.volume_up_rounded
                                      : Icons.hearing_rounded,
                                  active: _calls.isSpeakerOn,
                                  tooltip: context.t('calls.speaker'),
                                  onTap: _calls.toggleSpeaker,
                                ),
                              ],
                              const SizedBox(width: 10),
                              _CallControlBtn(
                                icon: Icons.person_add_alt_1_rounded,
                                active: true,
                                tooltip: context.t('calls.invite'),
                                onTap: _openInviteSheet,
                              ),
                              const SizedBox(width: 14),
                              Material(
                                color: const Color(0xFFEF4444),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _hangUp,
                                  child: const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: Icon(
                                      Icons.call_end_rounded,
                                      color: Colors.white,
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStage({
    required List<CallParticipant> peers,
    required bool isWide,
    required bool isVideoRoom,
  }) {
    if (peers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isVideoRoom ? Icons.videocam_rounded : Icons.call_rounded,
                size: 48,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.t('calls.waiting_others'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    if (peers.length == 1) {
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isWide ? 960 : double.infinity),
          child: _PeerTile(
            participant: peers.first,
            session: _calls.peerSessionFor(peers.first.userId),
            large: true,
          ),
        ),
      );
    }

    final cols = isWide ? (peers.length >= 5 ? 3 : 2) : (peers.length <= 2 ? 1 : 2);
    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: isWide ? 1.45 : 0.92,
      ),
      itemCount: peers.length,
      itemBuilder: (_, idx) => _PeerTile(
        participant: peers[idx],
        session: _calls.peerSessionFor(peers[idx].userId),
        large: false,
      ),
    );
  }
}

class _PeerTile extends StatelessWidget {
  final CallParticipant participant;
  final RemotePeerSession? session;
  final bool large;

  const _PeerTile({
    required this.participant,
    required this.session,
    required this.large,
  });

  @override
  Widget build(BuildContext context) {
    final name = participant.profile?.username ?? 'Ngenou';
    final avatarUrl = participant.profile?.avatarUrl;
    final showVideo =
        session != null &&
        session!.rendererReady &&
        session!.renderer != null &&
        session!.hasVideoTrack &&
        !participant.isVideoOff;
    final isRinging = participant.status == CallParticipantStatus.ringing;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF162033),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isRinging
              ? const Color(0xFFF59E0B).withValues(alpha: 0.65)
              : Colors.white.withValues(alpha: 0.12),
          width: isRinging ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              RTCVideoView(
                session!.renderer!,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              )
            else
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF17223B), Color(0xFF0F172A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UserAvatar(
                        name: name,
                        avatarUrl: avatarUrl,
                        radius: large ? 58 : 36,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: large ? 20 : 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (isRinging) ...[
                        const SizedBox(height: 4),
                        Text(
                          context.t('calls.ringing'),
                          style: const TextStyle(
                            color: Color(0xFFFBBF24),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.56),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (participant.isMuted) ...[
                      const Icon(
                        Icons.mic_off_rounded,
                        color: Color(0xFFF87171),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CallControlBtn extends StatelessWidget {
  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _CallControlBtn({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Icon(
              icon,
              size: 22,
              color: active ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ),
      ),
    );
  }
}

class _InviteToCallSheet extends StatefulWidget {
  final Set<String> excludedUserIds;
  final Future<void> Function(PublicProfile user) onInvite;

  const _InviteToCallSheet({
    required this.excludedUserIds,
    required this.onInvite,
  });

  @override
  State<_InviteToCallSheet> createState() => _InviteToCallSheetState();
}

class _InviteToCallSheetState extends State<_InviteToCallSheet> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  List<PublicProfile> _candidates = [];
  final Set<String> _invitedNow = {};

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final friends = await SocialFriendsService.fetchMyFriendships();
      final list = friends
          .where((f) => f.status == 'accepted')
          .map((f) => f.otherUser)
          .where((u) => !widget.excludedUserIds.contains(u.id))
          .toList();
      if (!mounted) return;
      setState(() {
        _candidates = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _search(String q) async {
    setState(() => _loading = true);
    try {
      final rows = await SocialFriendsService.searchUsers(q);
      if (!mounted) return;
      setState(() {
        _candidates = rows
            .where((u) => !widget.excludedUserIds.contains(u.id))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: c.divider,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Row(
              children: [
                Icon(Icons.person_add_alt_1_rounded, color: c.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t('calls.invite_sheet_title'),
                    style: context.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: context.t('calls.search_user_hint'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: c.subtleSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) {
                if (v.trim().isEmpty) {
                  _loadInitial();
                } else {
                  _search(v);
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _candidates.isEmpty
                ? Center(
                    child: Text(
                      context.t('calls.no_users_found'),
                      style: context.text.bodyMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: _candidates.length,
                    itemBuilder: (_, idx) {
                      final u = _candidates[idx];
                      final invited = _invitedNow.contains(u.id);
                      return ListTile(
                        leading: UserAvatar(
                          name: u.username,
                          avatarUrl: u.avatarUrl,
                          radius: 20,
                        ),
                        title: Text(
                          u.username,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: invited
                              ? null
                              : () async {
                                  setState(() => _invitedNow.add(u.id));
                                  await widget.onInvite(u);
                                },
                          child: Text(
                            invited
                                ? context.t('calls.invited')
                                : context.t('calls.invite'),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
