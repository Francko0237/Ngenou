import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/call_models.dart';
import '../../core/services/call_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/user_avatar.dart';

/// Salle de contrôle native ultra-légère : affiche les participants, le minuteur,
/// le bouton d'invitation en direct (+) et ouvre/rouvre la salle audio/vidéo
/// WebRTC temps réel sur `www.ngenou.top/call/`.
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
    final isVideo = room?.isVideo ?? false;
    final lang = Localizations.localeOf(context).languageCode;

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
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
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
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                statusText,
                                style: TextStyle(
                                  color: _calls.statusMessage == 'no_answer'
                                      ? const Color(0xFFF87171)
                                      : Colors.white.withValues(alpha: 0.72),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: context.t('calls.invite'),
                          icon: const Icon(
                            Icons.person_add_alt_1_rounded,
                            color: Colors.white,
                          ),
                          onPressed: room == null ? null : _openInviteSheet,
                        ),
                      ],
                    ),
                    const Spacer(),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 18,
                      runSpacing: 18,
                      children: peers.isEmpty
                          ? [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircleAvatar(
                                    radius: 44,
                                    backgroundColor: Color(0xFF1E293B),
                                    child: Icon(
                                      Icons.call_rounded,
                                      size: 40,
                                      color: Colors.white70,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    context.t('calls.waiting_others'),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ]
                          : peers.map((p) {
                              final name = p.profile?.username ?? 'Ngenou';
                              final isRinging =
                                  p.status == CallParticipantStatus.ringing;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isRinging
                                            ? const Color(0xFFF59E0B)
                                            : const Color(0xFF10B981),
                                        width: 2.5,
                                      ),
                                    ),
                                    child: UserAvatar(
                                      name: name,
                                      avatarUrl: p.profile?.avatarUrl,
                                      radius: peers.length == 1 ? 52 : 36,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isRinging
                                        ? context.t('calls.ringing')
                                        : context.t('calls.connected'),
                                    style: TextStyle(
                                      color: isRinging
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFF34D399),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141E33),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            context.t('calls.web_room_hint'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF3CC8E8),
                              foregroundColor: const Color(0xFF0B1220),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                            ),
                            onPressed: () =>
                                _calls.openActiveWebCall(lang: lang),
                            icon: Icon(
                              isVideo
                                  ? Icons.videocam_rounded
                                  : Icons.open_in_new_rounded,
                            ),
                            label: Text(
                              context.t('calls.open_web_call'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Material(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _openInviteSheet,
                            child: const Padding(
                              padding: EdgeInsets.all(16),
                              child: Icon(
                                Icons.person_add_alt_1_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Material(
                          color: const Color(0xFFEF4444),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _calls.leaveOrEndCall(),
                            child: const Padding(
                              padding: EdgeInsets.all(18),
                              child: Icon(
                                Icons.call_end_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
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
