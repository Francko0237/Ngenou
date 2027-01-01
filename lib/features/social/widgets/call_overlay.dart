import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/call_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../call_screen_page.dart';

/// Overlay global monté dans `NgenouApp.builder` pour :
/// 1. Afficher la bannière d'appel entrant (1-à-1, groupe ou escalade).
/// 2. Afficher la pilule flottante quand un appel actif est minimisé.
class GlobalCallOverlay extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;

  const GlobalCallOverlay({super.key, required this.navigatorKey});

  @override
  State<GlobalCallOverlay> createState() => _GlobalCallOverlayState();
}

class _GlobalCallOverlayState extends State<GlobalCallOverlay> {
  final CallService _calls = CallService.instance;

  @override
  void initState() {
    super.initState();
    _calls.addListener(_onChanged);
  }

  @override
  void dispose() {
    _calls.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _openCallScreen() {
    _calls.setMinimized(false);
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => const CallScreenPage()));
  }

  @override
  Widget build(BuildContext context) {
    final incoming = _calls.incomingCall;
    final active = _calls.activeRoom;
    final showMinimized = active != null && _calls.minimized;

    if (incoming == null && !showMinimized) {
      return const SizedBox.shrink();
    }

    final c = context.colors;

    return IgnorePointer(
      ignoring: false,
      child: Stack(
        children: [
          // ── Incoming Call Banner ───────────────────────────────────────────
          if (incoming != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: 16,
              right: 16,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Material(
                    color: const Color(0xFF0F172A),
                    elevation: 10,
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          UserAvatar(
                            name: incoming.caller.username,
                            avatarUrl: incoming.caller.avatarUrl,
                            radius: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  incoming.room.isGroup &&
                                          (incoming.room.title?.isNotEmpty ??
                                              false)
                                      ? incoming.room.title!
                                      : incoming.caller.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Icon(
                                      incoming.room.isVideo
                                          ? Icons.videocam_rounded
                                          : Icons.call_rounded,
                                      size: 14,
                                      color: const Color(0xFF34D399),
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        incoming.isEscalatedGroupInvite
                                            ? context.t('calls.incoming_invite', {
                                                'name': incoming.caller.username,
                                              })
                                            : (incoming.room.isVideo
                                                  ? context.t('calls.incoming_video')
                                                  : context.t('calls.incoming_audio')),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.78),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Semantics(
                            label: context.t('calls.decline'),
                            button: true,
                            child: IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xFFEF4444),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => _calls.declineIncomingCall(),
                              icon: const Icon(Icons.call_end_rounded, size: 20),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (incoming.room.isVideo) ...[
                            Semantics(
                              label: context.t('calls.accept_audio'),
                              button: true,
                              child: IconButton(
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () async {
                                  final ok = await _calls.acceptIncomingCall(
                                    withVideo: false,
                                  );
                                  if (ok && mounted) _openCallScreen();
                                },
                                icon: const Icon(Icons.call_rounded, size: 19),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Semantics(
                            label: context.t('calls.accept'),
                            button: true,
                            child: IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () async {
                                final ok = await _calls.acceptIncomingCall(
                                  withVideo: incoming.room.isVideo,
                                );
                                if (ok && mounted) _openCallScreen();
                              },
                              icon: Icon(
                                incoming.room.isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.call_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Minimized Active Call Floating Pill ────────────────────────────
          if (showMinimized)
            Positioned(
              right: 16,
              bottom: 84,
              child: Material(
                color: c.primary,
                elevation: 8,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  onTap: _openCallScreen,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          active.isVideo
                              ? Icons.videocam_rounded
                              : Icons.call_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _calls.formattedDuration,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _calls.openActiveWebCall(
                            lang: Localizations.localeOf(context).languageCode,
                          ),
                          child: const Icon(
                            Icons.open_in_new_rounded,
                            color: Colors.white,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: _calls.leaveOrEndCall,
                          child: const Icon(
                            Icons.call_end_rounded,
                            color: Color(0xFFFFD6D6),
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
