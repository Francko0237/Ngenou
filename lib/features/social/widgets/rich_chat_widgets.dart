import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/chat_media_service.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import 'in_app_pdf_viewer_page.dart';

const List<String> kDefaultChatEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String body;
  final String messageType; // text | image | document | audio | voice
  final String? mediaUrl;
  final String? mediaName;
  final int? mediaDurationMs;
  final String? replyToId;
  final String? replyToSenderName;
  final String? replyToPreview;
  final bool isDelivered;
  final bool isRead;
  final Map<String, List<String>> reactions; // emoji -> list of userIds
  final DateTime createdAt;

  const ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.body,
    this.messageType = 'text',
    this.mediaUrl,
    this.mediaName,
    this.mediaDurationMs,
    this.replyToId,
    this.replyToSenderName,
    this.replyToPreview,
    this.isDelivered = true,
    this.isRead = false,
    this.reactions = const {},
    required this.createdAt,
  });

  String get shortPreview {
    return switch (messageType) {
      'image' => '📷 ${AppL10n.tr('social_chat.media_image')}',
      'document' =>
        '📄 ${mediaName ?? AppL10n.tr('social_chat.media_document_fallback')}',
      'audio' =>
        '🎵 ${mediaName ?? AppL10n.tr('social_chat.media_audio_fallback')}',
      'voice' => '🎤 ${AppL10n.tr('social_chat.media_voice')}',
      _ => body,
    };
  }
}

bool isSameChatDay(DateTime a, DateTime b) {
  final la = a.toLocal();
  final lb = b.toLocal();
  return la.year == lb.year && la.month == lb.month && la.day == lb.day;
}

class ChatDateDivider extends StatelessWidget {
  final DateTime date;
  const ChatDateDivider({super.key, required this.date});

  String _label(BuildContext context) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return context.t('community.today');
    if (diff == 1) return context.t('community.yesterday');

    final months = context.t('social_chat.months_short').split(',');
    final monthName = local.month >= 1 && local.month <= months.length
        ? months[local.month - 1]
        : '${local.month}';
    return '${local.day} $monthName ${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(_label(context), style: context.text.labelSmall),
        ),
      ),
    );
  }
}

class ChatMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final String myUid;
  final bool showSenderName;
  final VoidCallback? onTapSender;
  final VoidCallback onReply;
  final ValueChanged<String> onToggleReaction;

  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.myUid,
    this.showSenderName = false,
    this.onTapSender,
    required this.onReply,
    required this.onToggleReaction,
  });

  bool get _isMine => message.senderId == myUid;

  void _showActionsSheet(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (ctx) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.colors.cardSurface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: context.colors.border),
              boxShadow: AppShadows.desktopDialog(
                isDark: Theme.of(context).brightness == Brightness.dark,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: kDefaultChatEmojis.map((emoji) {
                    final already =
                        message.reactions[emoji]?.contains(myUid) ?? false;
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        Navigator.pop(ctx);
                        onToggleReaction(emoji);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: already
                              ? Theme.of(
                                  context,
                                ).primaryColor.withValues(alpha: 0.18)
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const Divider(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onReply();
                      },
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: Text(
                        context.tRead('social_chat.reply_to_this_message'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final local = message.createdAt.toLocal();
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    final hasReactions = message.reactions.values.any((l) => l.isNotEmpty);

    return Align(
      alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: hasReactions ? 10 : 6),
        child: Column(
          crossAxisAlignment: _isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: () => _showActionsSheet(context),
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.76,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: _isMine
                      ? primary
                      : (isDark
                            ? const Color(0xFF1F2330)
                            : context.colors.cardSurface),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(_isMine ? 16 : 4),
                    bottomRight: Radius.circular(_isMine ? 4 : 16),
                  ),
                  border: _isMine
                      ? null
                      : Border.all(color: context.colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showSenderName && !_isMine) ...[
                      GestureDetector(
                        onTap: onTapSender,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                message.senderName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: primary,
                                  decoration: onTapSender != null
                                      ? TextDecoration.underline
                                      : null,
                                  decorationColor: primary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              if (onTapSender != null) ...[
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 13,
                                  color: primary.withValues(alpha: 0.8),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (message.replyToId != null &&
                        message.replyToPreview != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _isMine
                              ? Colors.black.withValues(alpha: 0.16)
                              : (isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.black.withValues(alpha: 0.05)),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: BorderSide(
                              color: _isMine ? Colors.white70 : primary,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              message.replyToSenderName ??
                                  context.t('social_chat.notif_type_message'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _isMine ? Colors.white : primary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              message.replyToPreview!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: _isMine
                                    ? Colors.white.withValues(alpha: 0.85)
                                    : (isDark
                                          ? Colors.white70
                                          : Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    _buildContent(context, isDark),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: _isMine
                                ? Colors.white70
                                : Colors.grey.shade500,
                          ),
                        ),
                        if (_isMine) ...[
                          const SizedBox(width: 4),
                          Icon(
                            message.isDelivered
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            size: 14.5,
                            color: message.isRead
                                ? const Color(0xFF7DD3FC)
                                : Colors.white70,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (hasReactions)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Wrap(
                  spacing: 4,
                  children: message.reactions.entries
                      .where((e) => e.value.isNotEmpty)
                      .map((e) {
                        final mine = e.value.contains(myUid);
                        return GestureDetector(
                          onTap: () => onToggleReaction(e.key),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: mine
                                  ? primary.withValues(alpha: 0.16)
                                  : context.colors.cardSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              border: Border.all(
                                color: mine ? primary : context.colors.border,
                              ),
                            ),
                            child: Text(
                              '${e.key} ${e.value.length}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        );
                      })
                      .toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, bool isDark) {
    final textColor = _isMine
        ? Colors.white
        : (isDark ? Colors.white : Colors.black87);

    switch (message.messageType) {
      case 'image':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.mediaUrl != null)
              GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => Dialog.fullscreen(
                    backgroundColor: Colors.black,
                    child: Stack(
                      children: [
                        Center(
                          child: InteractiveViewer(
                            child: Image.network(message.mediaUrl!),
                          ),
                        ),
                        Positioned(
                          top: 16,
                          right: 16,
                          child: SafeArea(
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: Image.network(
                      message.mediaUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
            if (message.body.trim().isNotEmpty &&
                message.body.trim() != '📷 Image') ...[
              const SizedBox(height: 6),
              Text(
                message.body,
                style: TextStyle(fontSize: 14.5, color: textColor),
              ),
            ],
          ],
        );

      case 'document':
        final docName =
            message.mediaName ??
            context.t('social_chat.media_document_fallback');
        final isPdf =
            docName.toLowerCase().endsWith('.pdf') ||
            (message.mediaUrl?.toLowerCase().contains('.pdf') ?? false);
        return InkWell(
          onTap: () async {
            final url = message.mediaUrl;
            if (url == null) return;
            if (isPdf) {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => InAppPdfViewerPage(url: url, title: docName),
                ),
              );
            } else {
              await launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _isMine
                  ? Colors.black.withValues(alpha: 0.16)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isPdf
                      ? Icons.picture_as_pdf_rounded
                      : Icons.insert_drive_file_rounded,
                  color: _isMine
                      ? Colors.white
                      : (isPdf
                            ? const Color(0xFFE11D48)
                            : Theme.of(context).primaryColor),
                  size: 26,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        docName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      Text(
                        isPdf
                            ? context.t('social_chat.tap_to_read_in_app')
                            : context.t('social_chat.tap_to_open'),
                        style: TextStyle(
                          fontSize: 11,
                          color: _isMine ? Colors.white70 : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  isPdf ? Icons.visibility_rounded : Icons.download_rounded,
                  size: 18,
                  color: textColor,
                ),
              ],
            ),
          ),
        );

      case 'voice':
      case 'audio':
        if (message.mediaUrl == null) {
          return Text(
            message.body,
            style: TextStyle(fontSize: 14.5, color: textColor),
          );
        }
        return _ChatAudioPlayerTile(
          url: message.mediaUrl!,
          title: message.messageType == 'voice'
              ? context.t('social_chat.media_voice')
              : (message.mediaName ??
                    context.t('social_chat.media_audio_fallback')),
          durationMs: message.mediaDurationMs,
          isMine: _isMine,
        );

      default:
        return Text(
          message.body,
          style: TextStyle(fontSize: 14.5, color: textColor),
        );
    }
  }
}

class _ChatAudioPlayerTile extends StatefulWidget {
  final String url;
  final String title;
  final int? durationMs;
  final bool isMine;

  const _ChatAudioPlayerTile({
    required this.url,
    required this.title,
    this.durationMs,
    required this.isMine,
  });

  @override
  State<_ChatAudioPlayerTile> createState() => _ChatAudioPlayerTileState();
}

class _ChatAudioPlayerTileState extends State<_ChatAudioPlayerTile> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  double _speed = 1.0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    if (widget.durationMs != null && widget.durationMs! > 0) {
      _duration = Duration(milliseconds: widget.durationMs!);
    }
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (mounted) {
        setState(() => _playing = s == PlayerState.playing);
      }
    });
    _posSub = _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _durSub = _player.onDurationChanged.listen((d) {
      if (mounted && d.inMilliseconds > 0) setState(() => _duration = d);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
    } else {
      await _player.play(UrlSource(widget.url));
      await _player.setPlaybackRate(_speed);
    }
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = next);
    try {
      await _player.setPlaybackRate(next);
    } catch (_) {}
  }

  Future<void> _seekToRatio(double ratio) async {
    final totalMs = _duration.inMilliseconds;
    if (totalMs <= 0) return;
    final target = Duration(
      milliseconds: (ratio.clamp(0.0, 1.0) * totalMs).round(),
    );
    await _player.seek(target);
    if (mounted) setState(() => _position = target);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String get _speedLabel => _speed == 1.5 ? '1.5x' : '${_speed.toInt()}x';

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMine
        ? Colors.white
        : (Theme.of(context).brightness == Brightness.dark
              ? Colors.white
              : Colors.black87);
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final progress = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    return SizedBox(
      width: 248,
      child: Row(
        children: [
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: widget.isMine
                  ? Colors.white.withValues(alpha: 0.22)
                  : Theme.of(context).primaryColor.withValues(alpha: 0.14),
              foregroundColor: widget.isMine
                  ? Colors.white
                  : Theme.of(context).primaryColor,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: _toggle,
            icon: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 4),
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final w = constraints.maxWidth.clamp(1.0, 400.0);
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _seekToRatio(d.localPosition.dx / w),
                      onHorizontalDragUpdate: (d) =>
                          _seekToRatio(d.localPosition.dx / w),
                      child: SizedBox(
                        height: 24,
                        width: w,
                        child: CustomPaint(
                          painter: _AudioSinusoidPainter(
                            progress: progress,
                            seed: widget.url.hashCode,
                            activeColor: fg,
                            inactiveColor: fg.withValues(alpha: 0.28),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      _playing || _position.inSeconds > 0
                          ? '${_fmt(_position)} / ${_fmt(_duration)}'
                          : _fmt(_duration),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: fg.withValues(alpha: 0.78),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _cycleSpeed,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: widget.isMine
                              ? Colors.white.withValues(alpha: 0.22)
                              : Theme.of(
                                  context,
                                ).primaryColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _speedLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: widget.isMine
                                ? Colors.white
                                : Theme.of(context).primaryColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioSinusoidPainter extends CustomPainter {
  final double progress;
  final int seed;
  final Color activeColor;
  final Color inactiveColor;

  _AudioSinusoidPainter({
    required this.progress,
    required this.seed,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const steps = 42;
    final stepX = size.width / (steps - 1);
    final splitX = size.width * progress;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final inactivePaint = Paint()
      ..color = inactiveColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final activePath = Path();
    final inactivePath = Path();
    bool startedActive = false;
    bool startedInactive = false;

    for (int i = 0; i < steps; i++) {
      final x = i * stepX;
      // Enveloppe pseudo-aléatoire déterministe + oscillation sinusoïdale
      final env =
          0.35 +
          0.65 *
              ((math.sin(i * 0.7 + (seed % 17)) *
                      math.cos(i * 0.35 + (seed % 7)))
                  .abs());
      final y = midY + math.sin(i * 0.95) * (size.height * 0.42 * env);

      if (x <= splitX) {
        if (!startedActive) {
          activePath.moveTo(x, y);
          startedActive = true;
        } else {
          activePath.lineTo(x, y);
        }
      } else {
        if (!startedInactive) {
          inactivePath.moveTo(x, y);
          startedInactive = true;
        } else {
          inactivePath.lineTo(x, y);
        }
      }
    }

    if (startedInactive) canvas.drawPath(inactivePath, inactivePaint);
    if (startedActive) canvas.drawPath(activePath, activePaint);

    // Curseur de position actuel
    if (progress > 0 && progress < 1) {
      canvas.drawCircle(
        Offset(splitX, midY),
        4.0,
        Paint()..color = activeColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AudioSinusoidPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.seed != seed;
}

class ChatComposerBar extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;
  final bool sending;
  final ChatMessageModel? replyTo;
  final VoidCallback onCancelReply;
  final Future<void> Function(String text) onSendText;
  final Future<void> Function({
    required Uint8List bytes,
    required String fileName,
    required String messageType,
    String? contentType,
    int? durationMs,
  })
  onSendMedia;

  const ChatComposerBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.sending,
    this.replyTo,
    required this.onCancelReply,
    required this.onSendText,
    required this.onSendMedia,
  });

  @override
  State<ChatComposerBar> createState() => _ChatComposerBarState();
}

class _ChatComposerBarState extends State<ChatComposerBar> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();

  bool _recording = false;
  bool _hasText = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  StreamSubscription<Amplitude>? _ampSub;
  double _wavePhase = 0.0;
  final List<double> _waveBars = List<double>.filled(24, 0.16, growable: true);

  // Confirmation visuelle pour fichier ou vocal avant envoi
  PickedChatMedia? _pendingMedia;
  Uint8List? _pendingVoiceBytes;
  int _pendingVoiceDurationMs = 0;
  bool _playingPreview = false;
  StreamSubscription<PlayerState>? _previewStateSub;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
    _previewStateSub = _previewPlayer.onPlayerStateChanged.listen((s) {
      if (mounted) {
        setState(() => _playingPreview = s == PlayerState.playing);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _recordTimer?.cancel();
    _ampSub?.cancel();
    _previewStateSub?.cancel();
    _previewPlayer.dispose();
    _recorder.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final next = widget.controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) {
      setState(() => _hasText = next);
    }
  }

  Future<void> _startRecording() async {
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tRead('social_chat.mic_permission_required'),
              ),
            ),
          );
        }
        return;
      }

      String path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }

      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );

      _recordTimer?.cancel();
      _ampSub?.cancel();
      _recordSeconds = 0;
      _waveBars.fillRange(0, _waveBars.length, 0.16);

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });

      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 90))
          .listen((amp) {
            if (!mounted) return;
            final db = amp.current.isFinite ? amp.current : -45.0;
            final norm = ((db + 50.0) / 50.0).clamp(0.12, 1.0);
            setState(() {
              _wavePhase += 0.45;
              _waveBars.removeAt(0);
              _waveBars.add(norm);
            });
          });

      if (mounted) {
        setState(() {
          _recording = true;
          _pendingVoiceBytes = null;
          _pendingMedia = null;
        });
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    try {
      await _recorder.cancel();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _recording = false;
        _recordSeconds = 0;
      });
    }
  }

  /// Termine l'enregistrement et affiche une confirmation visuelle (aperçu + écoute)
  /// avant l'envoi définitif.
  Future<void> _finishToPreview() async {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    final durationMs = (_recordSeconds.clamp(1, 600)) * 1000;
    try {
      final path = await _recorder.stop();
      if (mounted) {
        setState(() {
          _recording = false;
          _recordSeconds = 0;
        });
      }
      if (path == null || path.isEmpty) return;

      final bytes = await XFile(path).readAsBytes();
      if (bytes.isEmpty) return;

      if (mounted) {
        setState(() {
          _pendingVoiceBytes = bytes;
          _pendingVoiceDurationMs = durationMs;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _recording = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _togglePreviewPlayback() async {
    if (_pendingVoiceBytes == null) return;
    if (_playingPreview) {
      await _previewPlayer.pause();
    } else {
      await _previewPlayer.play(BytesSource(_pendingVoiceBytes!));
    }
  }

  Future<void> _confirmSendVoice() async {
    final bytes = _pendingVoiceBytes;
    if (bytes == null || widget.sending) return;
    await _previewPlayer.stop();
    final durationMs = _pendingVoiceDurationMs;
    await widget.onSendMedia(
      bytes: bytes,
      fileName: 'vocal_${DateTime.now().millisecondsSinceEpoch}.m4a',
      messageType: 'voice',
      contentType: 'audio/mp4',
      durationMs: durationMs,
    );
    if (mounted) {
      setState(() {
        _pendingVoiceBytes = null;
        _pendingVoiceDurationMs = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tRead('social_chat.voice_sent')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _pickAndStage(String kind) async {
    try {
      PickedChatMedia? picked;
      if (kind == 'image') picked = await ChatMediaService.pickImage();
      if (kind == 'document') picked = await ChatMediaService.pickDocument();
      if (kind == 'audio') picked = await ChatMediaService.pickAudio();
      if (picked == null || !mounted) return;

      setState(() {
        _pendingMedia = picked;
        _pendingVoiceBytes = null;
      });
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _confirmSendMedia() async {
    final media = _pendingMedia;
    if (media == null || widget.sending) return;
    await widget.onSendMedia(
      bytes: media.bytes,
      fileName: media.fileName,
      messageType: media.messageType,
      contentType: media.contentType,
    );
    if (mounted) {
      setState(() => _pendingMedia = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tRead('social_chat.file_sent', {'name': media.fileName}),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _formatBytes(BuildContext context, int bytes) {
    if (bytes < 1024) {
      return '$bytes ${context.t('social_chat.byte_unit')}';
    }
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.round()} ${context.t('social_chat.kb_unit')}';
    }
    return '${(kb / 1024).toStringAsFixed(1)} ${context.t('social_chat.mb_unit')}';
  }

  void _openAttachmentSheet() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(
                Icons.image_rounded,
                color: Color(0xFF1877F2),
              ),
              title: Text(context.tRead('social_chat.attach_image')),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndStage('image');
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.insert_drive_file_rounded,
                color: Color(0xFFF59E0B),
              ),
              title: Text(context.tRead('social_chat.attach_document')),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndStage('document');
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.audiotrack_rounded,
                color: Color(0xFF8B5CF6),
              ),
              title: Text(context.tRead('social_chat.attach_audio')),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndStage('audio');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final minStr = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final secStr = (_recordSeconds % 60).toString().padLeft(2, '0');
    final voiceSecs = (_pendingVoiceDurationMs / 1000).round();
    final voiceStr =
        '${voiceSecs ~/ 60}:${(voiceSecs % 60).toString().padLeft(2, '0')}';

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: context.colors.cardSurface,
          border: Border(top: BorderSide(color: context.colors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.sending)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LinearProgressIndicator(minHeight: 3),
                    const SizedBox(height: 4),
                    Text(
                      context.t('social_chat.sending_in_progress'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.replyTo != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: primary, width: 3)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t('social_chat.reply_to_sender', {
                              'name': widget.replyTo!.senderName,
                            }),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: primary,
                            ),
                          ),
                          Text(
                            widget.replyTo!.shortPreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onCancelReply,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            if (_pendingMedia != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.14 : 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    if (_pendingMedia!.messageType == 'image')
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          _pendingMedia!.bytes,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _pendingMedia!.messageType == 'audio'
                              ? Icons.audiotrack_rounded
                              : (_pendingMedia!.fileName.toLowerCase().endsWith(
                                      '.pdf',
                                    )
                                    ? Icons.picture_as_pdf_rounded
                                    : Icons.insert_drive_file_rounded),
                          color: primary,
                        ),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pendingMedia!.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.t('social_chat.ready_to_send', {
                              'size': _formatBytes(
                                context,
                                _pendingMedia!.bytes.lengthInBytes,
                              ),
                            }),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.t('social_chat.remove_btn'),
                      onPressed: widget.sending
                          ? null
                          : () => setState(() => _pendingMedia = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                    FilledButton.icon(
                      onPressed: widget.sending ? null : _confirmSendMedia,
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: Text(context.t('common.send')),
                    ),
                  ],
                ),
              ),
            if (_pendingVoiceBytes != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2ECC71).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF2ECC71).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF2ECC71),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _togglePreviewPlayback,
                      icon: Icon(
                        _playingPreview
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t('social_chat.voice_ready', {
                              'duration': voiceStr,
                            }),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            context.t('social_chat.voice_preview_hint'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.t('social_chat.delete_voice_tooltip'),
                      onPressed: widget.sending
                          ? null
                          : () async {
                              await _previewPlayer.stop();
                              if (mounted) {
                                setState(() {
                                  _pendingVoiceBytes = null;
                                  _pendingVoiceDurationMs = 0;
                                });
                              }
                            },
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: widget.sending ? null : _confirmSendVoice,
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: Text(context.t('common.send')),
                    ),
                  ],
                ),
              ),
            if (_recording)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.t('common.cancel'),
                      onPressed: _cancelRecording,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                      ),
                    ),
                    const Icon(
                      Icons.fiber_manual_record_rounded,
                      color: Colors.redAccent,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$minStr:$secStr',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 28,
                        child: CustomPaint(
                          painter: _SinusoidWavePainter(
                            bars: List<double>.from(_waveBars),
                            phase: _wavePhase,
                            color: primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: widget.sending ? null : _finishToPreview,
                      icon: const Icon(Icons.stop_circle_rounded, size: 18),
                      label: Text(context.t('common.done')),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  IconButton(
                    tooltip: context.t('social_chat.attach_tooltip'),
                    onPressed: widget.sending ? null : _openAttachmentSheet,
                    icon: const Icon(Icons.attach_file_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) {
                        if (v.trim().isNotEmpty && !widget.sending) {
                          widget.onSendText(v.trim());
                        }
                      },
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        filled: true,
                        fillColor: context.colors.subtleSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          borderSide: BorderSide(
                            color: context.colors.primary,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (_hasText)
                    FilledButton(
                      onPressed: widget.sending
                          ? null
                          : () => widget.onSendText(
                              widget.controller.text.trim(),
                            ),
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(13),
                      ),
                      child: widget.sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 20),
                    )
                  else
                    FilledButton.tonal(
                      onPressed: widget.sending ? null : _startRecording,
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(13),
                      ),
                      child: const Icon(Icons.mic_rounded, size: 22),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SinusoidWavePainter extends CustomPainter {
  final List<double> bars;
  final double phase;
  final Color color;

  _SinusoidWavePainter({
    required this.bars,
    required this.phase,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final midY = size.height / 2;
    final count = bars.length;
    final stepX = size.width / math.max(1, count - 1);

    // Dessiner une courbe sinusoïdale modulée par l'amplitude micro
    final path = Path();
    for (int i = 0; i < count; i++) {
      final x = i * stepX;
      final amp = bars[i] * (size.height * 0.44);
      final y = midY + math.sin(phase + i * 0.65) * amp;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SinusoidWavePainter oldDelegate) => true;
}
