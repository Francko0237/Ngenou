import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/chat_media_service.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/media_offline_cache_service.dart';
import '../../../core/services/permission_rationale_service.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import 'in_app_pdf_viewer_page.dart';

const List<String> kDefaultChatEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

const List<String> kExtendedChatEmojis = [
  '👍', '❤️', '😂', '😮', '😢', '🙏', '🔥', '👏',
  '🎉', '💯', '😍', '🥳', '🤯', '🤔', '😎', '💪',
  '🙌', '👀', '✨', '🚀', '📚', '💡', '✅', '❌',
  '🤝', '👌', '✌️', '🫡', '🤓', '🧠', '⚡', '🏆',
  '🎯', '📝', '🎓', '💬', '❤️‍🔥', '🥺', '😅', '😁',
  '🤩', '😤', '😴', '🤗', '🫶', '🌟', '📌', '🔔',
];

String normalizeChatEmoji(String emoji) => emoji.replaceAll('\uFE0F', '').trim();

bool hasUserChatReaction(
  Map<String, List<String>> reactions,
  String userId,
  String emoji,
) {
  final target = normalizeChatEmoji(emoji);
  for (final entry in reactions.entries) {
    if (normalizeChatEmoji(entry.key) == target &&
        entry.value.contains(userId)) {
      return true;
    }
  }
  return false;
}

Map<String, List<String>> applySingleUserReaction(
  Map<String, List<String>> current,
  String userId,
  String emoji,
) {
  final alreadySame = hasUserChatReaction(current, userId, emoji);
  final next = <String, List<String>>{};
  for (final entry in current.entries) {
    final filtered = entry.value.where((id) => id != userId).toList();
    if (filtered.isNotEmpty) {
      next[entry.key] = filtered;
    }
  }
  if (!alreadySame) {
    next.putIfAbsent(emoji, () => []).add(userId);
  }
  return next;
}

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
  final bool isSending;
  final bool isQueuedOffline;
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
    this.isSending = false,
    this.isQueuedOffline = false,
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
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: c.cardSurface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: c.border),
          ),
          child: Text(
            _label(context),
            style: context.text.labelSmall?.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class ChatMessageBubble extends StatefulWidget {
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

  @override
  State<ChatMessageBubble> createState() => _ChatMessageBubbleState();
}

class _ChatMessageBubbleState extends State<ChatMessageBubble>
    with SingleTickerProviderStateMixin {
  static const double _kSwipeThreshold = 56.0;
  static const double _kMaxSwipeDrag = 76.0;

  bool _hovered = false;
  double _dragOffset = 0.0;
  bool _replyTriggered = false;
  bool _blockSwipeReply = false;
  final GlobalKey _bubbleKey = GlobalKey();
  late final AnimationController _snapCtrl;
  Animation<double>? _snapAnim;

  @override
  void initState() {
    super.initState();
    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
      if (_snapAnim != null && mounted) {
        setState(() => _dragOffset = _snapAnim!.value);
      }
    });
  }

  @override
  void dispose() {
    _snapCtrl.dispose();
    super.dispose();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_blockSwipeReply) return;
    final dx = details.delta.dx;
    if (dx == 0) return;
    _snapCtrl.stop();
    final nextRaw = _dragOffset + (dx > 0 && _dragOffset >= _kSwipeThreshold
        ? dx * 0.28
        : dx);
    final next = nextRaw.clamp(0.0, _kMaxSwipeDrag);
    if (next >= _kSwipeThreshold && !_replyTriggered) {
      _replyTriggered = true;
      HapticFeedback.lightImpact();
    }
    if (next != _dragOffset) {
      setState(() => _dragOffset = next);
    }
  }

  void _snapBack({required bool triggerReply}) {
    final shouldReply = triggerReply && _replyTriggered;
    _replyTriggered = false;
    if (shouldReply) {
      widget.onReply();
    }
    if (_dragOffset <= 0.0) return;
    _snapAnim = Tween<double>(begin: _dragOffset, end: 0.0).animate(
      CurvedAnimation(parent: _snapCtrl, curve: Curves.easeOutCubic),
    );
    _snapCtrl.forward(from: 0);
  }

  bool get _isMine => widget.message.senderId == widget.myUid;

  void _showExtendedEmojiPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDesktop = ctx.isDesktop;
        final sheet = _EmojiReactionPickerSheet(
          reactions: widget.message.reactions,
          myUid: widget.myUid,
          onSelect: (emoji) {
            ChatSoundService.instance.playReactionPick();
            Navigator.pop(ctx);
            widget.onToggleReaction(emoji);
          },
        );
        if (isDesktop) {
          return Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: sheet,
            ),
          );
        }
        return sheet;
      },
    );
  }

  void _showActionsSheet(BuildContext context) {
    ChatSoundService.instance.playMessageHold();
    HapticFeedback.selectionClick();
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final message = widget.message;
    final screen = MediaQuery.of(context).size;
    final safeTop = MediaQuery.of(context).padding.top + 12;
    final safeBottom = MediaQuery.of(context).padding.bottom + 16;

    Rect? bubbleRect;
    final box = _bubbleKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      final topLeft = box.localToGlobal(Offset.zero);
      bubbleRect = topLeft & box.size;
    }

    const pillEstimatedWidth = 308.0;
    const pillHeight = 52.0;
    const actionsHeight = 46.0;
    final showBelow = bubbleRect != null && bubbleRect.top < (safeTop + pillHeight + 48);

    double topPos;
    if (bubbleRect == null) {
      topPos = (screen.height - (pillHeight + actionsHeight + 12)) / 2;
    } else if (showBelow) {
      topPos = (bubbleRect.bottom + 8).clamp(
        safeTop,
        screen.height - safeBottom - pillHeight - actionsHeight - 16,
      );
    } else {
      topPos = (bubbleRect.top - pillHeight - 8).clamp(
        safeTop,
        screen.height - safeBottom - pillHeight - actionsHeight - 16,
      );
    }

    const horizontalMargin = 14.0;
    final canCopy =
        message.messageType == 'text' && message.body.trim().isNotEmpty;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, anim, secondaryAnim) {
        final reactionPill = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: c.elevatedSurface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: c.border),
            boxShadow: AppShadows.desktopDialog(isDark: isDark),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...kDefaultChatEmojis.map((emoji) {
                final already = hasUserChatReaction(
                  message.reactions,
                  widget.myUid,
                  emoji,
                );
                return InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    ChatSoundService.instance.playReactionPick();
                    Navigator.pop(ctx);
                    widget.onToggleReaction(emoji);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: already ? c.primaryContainer : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      emoji,
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.05,
                        fontFamilyFallback: AppTypography.emojiFontFallback,
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(width: 2),
              Tooltip(
                message: ctx.tRead('social_chat.more_reactions_tooltip'),
                child: Material(
                  color: c.subtleSurface,
                  shape: CircleBorder(side: BorderSide(color: c.border)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showExtendedEmojiPicker(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        Icons.add_rounded,
                        size: 20,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        final actionPill = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: c.elevatedSurface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: c.border),
            boxShadow: AppShadows.desktopDialog(isDark: isDark),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: c.textPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => widget.onReply(),
                  );
                },
                icon: Icon(Icons.reply_rounded, size: 17, color: c.primary),
                label: Text(
                  ctx.tRead('social_chat.reply_short'),
                  style: ctx.text.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (canCopy) ...[
                Container(
                  width: 1,
                  height: 18,
                  color: c.divider,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: c.textPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: message.body));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.tRead('common.copied')),
                        duration: const Duration(milliseconds: 1400),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: c.textSecondary,
                  ),
                  label: Text(
                    ctx.tRead('common.copy'),
                    style: ctx.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

        double? leftPos;
        double? rightPos;
        if (bubbleRect == null) {
          leftPos = math.max(
            horizontalMargin,
            (screen.width - pillEstimatedWidth) / 2,
          );
        } else if (_isMine) {
          rightPos = (screen.width - bubbleRect.right).clamp(
            horizontalMargin,
            math.max(horizontalMargin, screen.width - pillEstimatedWidth),
          );
        } else {
          leftPos = bubbleRect.left.clamp(
            horizontalMargin,
            math.max(horizontalMargin, screen.width - pillEstimatedWidth),
          );
        }

        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);

        return Stack(
          children: [
            Positioned(
              top: topPos,
              left: leftPos,
              right: rightPos,
              child: Material(
                color: Colors.transparent,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
                  alignment: _isMine
                      ? Alignment.bottomRight
                      : Alignment.bottomLeft,
                  child: FadeTransition(
                    opacity: anim,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: _isMine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        reactionPill,
                        const SizedBox(height: 8),
                        actionPill,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _hoverActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.cardSurface,
        shape: CircleBorder(side: BorderSide(color: c.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 15, color: c.textSecondary),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = context.isDesktop;
    final message = widget.message;
    final local = message.createdAt.toLocal();
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    if (message.messageType == 'call_log') {
      final isVideo = message.body.toLowerCase().contains('vid');
      final isMissed = message.body.toLowerCase().contains('manq') ||
          message.body.toLowerCase().contains('miss') ||
          message.body.toLowerCase().contains('refus');
      final iconColor = isMissed ? c.error : c.success;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: isMissed
                  ? c.error.withValues(alpha: isDark ? 0.16 : 0.09)
                  : c.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isMissed ? c.error.withValues(alpha: 0.35) : c.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isMissed
                      ? (isVideo
                            ? Icons.missed_video_call_rounded
                            : Icons.phone_missed_rounded)
                      : (isVideo
                            ? Icons.videocam_rounded
                            : Icons.call_rounded),
                  size: 16,
                  color: iconColor,
                ),
                const SizedBox(width: 7),
                Text(
                  message.body,
                  style: context.text.labelMedium?.copyWith(
                    color: isMissed ? iconColor : c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  timeStr,
                  style: context.text.labelSmall?.copyWith(
                    color: c.textSecondary,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasReactions = message.reactions.values.any((l) => l.isNotEmpty);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxBubbleWidth = math.min(constraints.maxWidth * 0.78, 520.0);

        final quickActions = (isDesktop && _hovered)
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _hoverActionButton(
                      icon: Icons.add_reaction_outlined,
                      tooltip: context.t('social_chat.dm_react_tooltip'),
                      onPressed: () => _showActionsSheet(context),
                    ),
                    const SizedBox(width: 4),
                    _hoverActionButton(
                      icon: Icons.reply_rounded,
                      tooltip: context.t('social_chat.dm_reply_tooltip'),
                      onPressed: widget.onReply,
                    ),
                  ],
                ),
              )
            : const SizedBox.shrink();

        final myBubbleBg = isDark
            ? Color.lerp(c.cardSurface, c.primary, 0.42)!
            : c.primary;
        final isTextOnly = message.messageType == 'text';
        final isImageMessage = message.messageType == 'image';
        final hasImageCaption =
            isImageMessage &&
            message.body.trim().isNotEmpty &&
            message.body.trim() != '📷 Image';

        final bubble = GestureDetector(
          onLongPress: () => _showActionsSheet(context),
          onSecondaryTap: () => _showActionsSheet(context),
          child: Container(
            key: _bubbleKey,
            constraints: BoxConstraints(maxWidth: maxBubbleWidth),
            padding: isImageMessage
                ? const EdgeInsets.all(3)
                : EdgeInsets.fromLTRB(
                    isTextOnly ? 12 : 8,
                    isTextOnly ? 8 : 8,
                    isTextOnly ? 10 : 8,
                    isTextOnly ? 7 : 6,
                  ),
            decoration: BoxDecoration(
              color: _isMine ? myBubbleBg : c.cardSurface,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(_isMine ? 16 : 4),
                topRight: Radius.circular(_isMine ? 4 : 16),
                bottomLeft: const Radius.circular(16),
                bottomRight: const Radius.circular(16),
              ),
              border: _isMine
                  ? (isDark
                        ? Border.all(
                            color: c.primary.withValues(alpha: 0.28),
                          )
                        : null)
                  : Border.all(color: c.border),
              boxShadow: (_isMine || isDark) ? null : AppShadows.cardLight(),
            ),
            child: isImageMessage
                ? IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.showSenderName && !_isMine) ...[
                          GestureDetector(
                            onTap: widget.onTapSender,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    message.senderName,
                                    style: context.text.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: c.primary,
                                      decoration: widget.onTapSender != null
                                          ? TextDecoration.underline
                                          : null,
                                      decorationColor: c.primary.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  if (widget.onTapSender != null) ...[
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 13,
                                      color: c.primary.withValues(alpha: 0.8),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (message.replyToId != null &&
                            message.replyToPreview != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _isMine
                                      ? Colors.black.withValues(
                                          alpha: isDark ? 0.24 : 0.14,
                                        )
                                      : c.subtleSurface,
                                ),
                                child: IntrinsicHeight(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        width: 3.5,
                                        color: _isMine
                                            ? (isDark
                                                  ? c.primary
                                                  : c.onPrimary.withValues(
                                                      alpha: 0.85,
                                                    ))
                                            : c.primary,
                                      ),
                                      Flexible(
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            9,
                                            6,
                                            11,
                                            6,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                message.replyToSenderName ??
                                                    context.t(
                                                      'social_chat.notif_type_message',
                                                    ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.text.labelSmall
                                                    ?.copyWith(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: _isMine
                                                          ? c.onPrimary
                                                          : c.primary,
                                                    ),
                                              ),
                                              const SizedBox(height: 1),
                                              Text(
                                                message.replyToPreview!,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                      color: _isMine
                                                          ? c.onPrimary
                                                                .withValues(
                                                                  alpha: 0.82,
                                                                )
                                                          : c.textSecondary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _buildContent(
                          context,
                          timeStr: timeStr,
                          maxImageWidth: maxBubbleWidth - 6,
                        ),
                        if (hasImageCaption)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(7, 2, 7, 4),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: _buildMetaRow(context, timeStr),
                            ),
                          ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                if (widget.showSenderName && !_isMine) ...[
                  GestureDetector(
                    onTap: widget.onTapSender,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 3, left: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            message.senderName,
                            style: context.text.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: c.primary,
                              decoration: widget.onTapSender != null
                                  ? TextDecoration.underline
                                  : null,
                              decorationColor: c.primary.withValues(alpha: 0.45),
                            ),
                          ),
                          if (widget.onTapSender != null) ...[
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 13,
                              color: c.primary.withValues(alpha: 0.8),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (message.replyToId != null &&
                    message.replyToPreview != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _isMine
                              ? Colors.black.withValues(alpha: isDark ? 0.24 : 0.14)
                              : c.subtleSurface,
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                width: 3.5,
                                color: _isMine
                                    ? (isDark
                                          ? c.primary
                                          : c.onPrimary.withValues(alpha: 0.85))
                                    : c.primary,
                              ),
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    9,
                                    6,
                                    11,
                                    6,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        message.replyToSenderName ??
                                            context.t(
                                              'social_chat.notif_type_message',
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.labelSmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: _isMine
                                                  ? c.onPrimary
                                                  : c.primary,
                                            ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        message.replyToPreview!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall?.copyWith(
                                          color: _isMine
                                              ? c.onPrimary.withValues(
                                                  alpha: 0.82,
                                                )
                                              : c.textSecondary,
                                        ),
                                      ),
                                    ],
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
                if (isTextOnly)
                  Stack(
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: message.body,
                              style: context.text.bodyMedium?.copyWith(
                                fontSize: 14.8,
                                color: _isMine ? c.onPrimary : c.textPrimary,
                                height: 1.36,
                              ),
                            ),
                            WidgetSpan(
                              child: SizedBox(
                                width: _isMine ? 60 : 40,
                                height: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: _buildMetaRow(context, timeStr),
                      ),
                    ],
                  )
                else if (isImageMessage) ...[
                  _buildContent(
                    context,
                    timeStr: timeStr,
                    maxImageWidth: maxBubbleWidth - 6,
                  ),
                  if (hasImageCaption)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(7, 2, 7, 4),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _buildMetaRow(context, timeStr),
                      ),
                    ),
                ] else ...[
                  _buildContent(context),
                  const SizedBox(height: 3),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: _buildMetaRow(context, timeStr),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

        final swipeProgress = (_dragOffset / _kSwipeThreshold).clamp(0.0, 1.0);

        final rowContent = Align(
          alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(bottom: hasReactions ? 4 : 6),
            child: Column(
              crossAxisAlignment: _isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_isMine) quickActions,
                    Flexible(child: bubble),
                    if (!_isMine) quickActions,
                  ],
                ),
                if (hasReactions)
                  Transform.translate(
                    offset: const Offset(0, -8),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: _isMine ? 0 : 10,
                        right: _isMine ? 10 : 0,
                      ),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: message.reactions.entries
                            .where((e) => e.value.isNotEmpty)
                            .map((e) {
                              final mine = e.value.contains(widget.myUid);
                              final totalCount = e.value.length;
                              return GestureDetector(
                                onTap: () {
                                  ChatSoundService.instance.playReactionPick();
                                  widget.onToggleReaction(e.key);
                                },
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: totalCount > 1 ? 8 : 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: mine
                                        ? c.primaryContainer
                                        : c.elevatedSurface,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    border: Border.all(
                                      color: mine ? c.primary : c.background,
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.28 : 0.10,
                                        ),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    totalCount > 1
                                        ? '${e.key} $totalCount'
                                        : e.key,
                                    style: context.text.labelSmall?.copyWith(
                                      fontSize: 12.5,
                                      height: 1.1,
                                      color: mine ? c.primary : c.textPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontFamilyFallback:
                                          AppTypography.emojiFontFallback,
                                    ),
                                  ),
                                ),
                              );
                            })
                            .toList(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );

        return MouseRegion(
          onEnter: isDesktop ? (_) => setState(() => _hovered = true) : null,
          onExit: isDesktop ? (_) => setState(() => _hovered = false) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: _onHorizontalDragUpdate,
            onHorizontalDragEnd: (_) => _snapBack(triggerReply: true),
            onHorizontalDragCancel: () => _snapBack(triggerReply: false),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (_dragOffset > 2)
                  Positioned(
                    left: 6,
                    child: Opacity(
                      opacity: swipeProgress,
                      child: Transform.scale(
                        scale: 0.7 + (0.3 * swipeProgress),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _replyTriggered
                                ? c.primaryContainer
                                : c.cardSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _replyTriggered ? c.primary : c.border,
                            ),
                          ),
                          child: Icon(
                            Icons.reply_rounded,
                            size: 18,
                            color: _replyTriggered
                                ? c.primary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(_dragOffset, 0),
                  child: rowContent,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetaRow(
    BuildContext context,
    String timeStr, {
    bool overlayOnImage = false,
  }) {
    final c = context.colors;
    final message = widget.message;
    final textColor = overlayOnImage
        ? Colors.white.withValues(alpha: 0.96)
        : (_isMine ? c.onPrimary.withValues(alpha: 0.72) : c.textSecondary);
    final checkColor = overlayOnImage
        ? Colors.white.withValues(alpha: 0.92)
        : c.onPrimary.withValues(alpha: 0.72);
    if (message.isQueuedOffline) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 12, color: textColor),
          const SizedBox(width: 3),
          Text(
            context.t('social_chat.pending_offline_short'),
            style: context.text.labelSmall?.copyWith(
              fontSize: 10,
              height: 1.0,
              color: textColor,
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          timeStr,
          style: context.text.labelSmall?.copyWith(
            fontSize: 10.5,
            height: 1.0,
            color: textColor,
          ),
        ),
        if (_isMine) ...[
          const SizedBox(width: 4),
          if (message.isSending)
            Icon(Icons.schedule_rounded, size: 13, color: checkColor)
          else if (message.isRead)
            const Icon(
              Icons.done_all_rounded,
              size: 15.5,
              color: Color(0xFF53BDEB),
            )
          else if (message.isDelivered)
            Icon(Icons.done_all_rounded, size: 15.5, color: checkColor)
          else
            Icon(Icons.done_rounded, size: 15.5, color: checkColor),
        ],
      ],
    );
  }

  Widget _buildContent(
    BuildContext context, {
    String? timeStr,
    double? maxImageWidth,
  }) {
    final c = context.colors;
    final message = widget.message;
    final textColor = _isMine ? c.onPrimary : c.textPrimary;

    switch (message.messageType) {
      case 'image':
        final hasCaption =
            message.body.trim().isNotEmpty &&
            message.body.trim() != '📷 Image';
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.mediaUrl != null)
              Builder(
                builder: (imgCtx) {
                  final rawUrl = message.mediaUrl!;
                  final isLocalFile =
                      !kIsWeb &&
                      !rawUrl.startsWith('http://') &&
                      !rawUrl.startsWith('https://');
                  final imgWidget = ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxImageWidth ?? 260,
                      maxHeight: 300,
                    ),
                    child: isLocalFile
                        ? Image.file(
                            File(rawUrl),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Padding(
                              padding: const EdgeInsets.all(16),
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: _isMine
                                    ? c.onPrimary.withValues(alpha: 0.78)
                                    : c.textSecondary,
                              ),
                            ),
                          )
                        : AppNetworkImage(
                            url: rawUrl,
                            fit: BoxFit.contain,
                            showErrorLabel: false,
                            errorWidget: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: _isMine
                                    ? c.onPrimary.withValues(alpha: 0.78)
                                    : c.textSecondary,
                              ),
                            ),
                          ),
                  );
                  return GestureDetector(
                    onTap: () async {
                      final ImageProvider provider = isLocalFile
                          ? FileImage(File(rawUrl))
                          : await resolveCachedMediaImageProvider(rawUrl);
                      if (!imgCtx.mounted) return;
                      FullScreenImageViewer.show(
                        imgCtx,
                        imageProvider: provider,
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(_isMine ? 13 : 2),
                        topRight: Radius.circular(_isMine ? 2 : 13),
                        bottomLeft: const Radius.circular(13),
                        bottomRight: const Radius.circular(13),
                      ),
                      child: (!hasCaption && timeStr != null)
                          ? Stack(
                              children: [
                                imgWidget,
                                Positioned(
                                  right: 7,
                                  bottom: 7,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.56,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: _buildMetaRow(
                                      context,
                                      timeStr,
                                      overlayOnImage: true,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : imgWidget,
                    ),
                  );
                },
              ),
            if (hasCaption)
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 6, 7, 2),
                child: Text(
                  message.body,
                  style: context.text.bodyMedium?.copyWith(
                    fontSize: 14.5,
                    color: textColor,
                    height: 1.38,
                  ),
                ),
              ),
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
          borderRadius: BorderRadius.circular(10),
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
              return;
            }
            if (!kIsWeb) {
              final localPath = await MediaOfflineCacheService.instance
                  .getOrDownload(url, fileName: docName);
              if (localPath != null) {
                if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
                  await launchUrl(
                    Uri.file(localPath),
                    mode: LaunchMode.externalApplication,
                  );
                } else {
                  await Share.shareXFiles([XFile(localPath)], text: docName);
                }
                return;
              }
              if (context.mounted) {
                showOfflineRequiredSnackBar(
                  context,
                  message: context.tRead('social_chat.media_offline_unavailable'),
                );
              }
              return;
            }
            await launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: _isMine
                  ? Colors.black.withValues(alpha: 0.16)
                  : c.subtleSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _isMine
                        ? c.onPrimary.withValues(alpha: 0.18)
                        : (isPdf
                              ? c.error.withValues(alpha: 0.12)
                              : c.primaryContainer),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isPdf
                        ? Icons.picture_as_pdf_rounded
                        : Icons.insert_drive_file_rounded,
                    color: _isMine
                        ? c.onPrimary
                        : (isPdf ? c.error : c.primary),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        docName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      Text(
                        isPdf
                            ? context.t('social_chat.tap_to_read_in_app')
                            : context.t('social_chat.tap_to_open'),
                        style: context.text.labelSmall?.copyWith(
                          color: _isMine
                              ? c.onPrimary.withValues(alpha: 0.78)
                              : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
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
            style: context.text.bodyMedium?.copyWith(
              fontSize: 14.5,
              color: textColor,
            ),
          );
        }
        return _ChatAudioPlayerTile(
          url: message.mediaUrl!,
          title: message.messageType == 'voice'
              ? null
              : (message.mediaName ??
                    context.t('social_chat.media_audio_fallback')),
          durationMs: message.mediaDurationMs,
          isMine: _isMine,
          onWaveformInteractChanged: (active) => _blockSwipeReply = active,
        );

      default:
        return Text(
          message.body,
          style: context.text.bodyMedium?.copyWith(
            fontSize: 14.5,
            color: textColor,
            height: 1.38,
          ),
        );
    }
  }
}

class _ChatAudioPlayerTile extends StatefulWidget {
  final String url;
  final String? title;
  final int? durationMs;
  final bool isMine;
  final ValueChanged<bool>? onWaveformInteractChanged;

  const _ChatAudioPlayerTile({
    required this.url,
    this.title,
    this.durationMs,
    required this.isMine,
    this.onWaveformInteractChanged,
  });

  @override
  State<_ChatAudioPlayerTile> createState() => _ChatAudioPlayerTileState();
}

class _ChatAudioPlayerTileState extends State<_ChatAudioPlayerTile> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  bool _sourceLoaded = false;
  double? _scrubRatio;
  double _speed = 1.0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  static final AudioContext _voiceAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.speech,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gainTransient,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {},
    ),
  );

  @override
  void initState() {
    super.initState();
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(
        _player.setAudioContext(_voiceAudioContext).catchError((_) {}),
      );
    }
    if (widget.durationMs != null && widget.durationMs! > 0) {
      _duration = Duration(milliseconds: widget.durationMs!);
    }
    if (!kIsWeb) {
      MediaOfflineCacheService.instance.prefetch(
        widget.url,
        fileName: widget.title ?? 'voice.m4a',
      );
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

  bool get _isLocalPath =>
      !kIsWeb &&
      !widget.url.startsWith('http://') &&
      !widget.url.startsWith('https://');

  Future<bool> _ensureSourceLoaded({bool notifyIfOffline = false}) async {
    if (_sourceLoaded) return true;
    if (_isLocalPath) {
      await _player.setSource(DeviceFileSource(widget.url));
    } else if (!kIsWeb) {
      final localPath = await MediaOfflineCacheService.instance.getOrDownload(
        widget.url,
        fileName: widget.title ?? 'voice.m4a',
      );
      if (localPath == null) {
        if (notifyIfOffline && mounted) {
          showOfflineRequiredSnackBar(
            context,
            message: context.tRead('social_chat.media_offline_unavailable'),
          );
        }
        return false;
      }
      await _player.setSource(DeviceFileSource(localPath));
    } else {
      await _player.setSourceUrl(widget.url);
    }
    _sourceLoaded = true;
    if (_duration.inMilliseconds <= 0) {
      final d = await _player.getDuration();
      if (d != null && d.inMilliseconds > 0 && mounted) {
        setState(() => _duration = d);
      }
    }
    return true;
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _player.pause();
        return;
      }
      if (!_sourceLoaded) {
        final ready = await _ensureSourceLoaded(notifyIfOffline: true);
        if (!ready) return;
        await _player.setPlaybackRate(_speed);
        if (_position > Duration.zero && _position < _duration) {
          await _player.seek(_position);
        }
        await _player.resume();
      } else if (_duration.inMilliseconds > 0 &&
          _position >= _duration - const Duration(milliseconds: 150)) {
        await _player.seek(Duration.zero);
        await _player.resume();
      } else {
        await _player.setPlaybackRate(_speed);
        await _player.resume();
      }
    } catch (_) {
      if (mounted) {
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('social_chat.media_offline_unavailable'),
        );
      }
    }
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = next);
    try {
      await _player.setPlaybackRate(next);
    } catch (_) {}
  }

  void _updateScrub(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    if (mounted) {
      setState(() {
        _scrubRatio = clamped;
        if (_duration.inMilliseconds > 0) {
          _position = Duration(
            milliseconds: (clamped * _duration.inMilliseconds).round(),
          );
        }
      });
    }
  }

  Future<void> _commitScrub(double ratio) async {
    final clamped = ratio.clamp(0.0, 1.0);
    try {
      final ready = await _ensureSourceLoaded(notifyIfOffline: true);
      if (!ready) {
        if (mounted) setState(() => _scrubRatio = null);
        return;
      }
      final totalMs = _duration.inMilliseconds;
      if (totalMs > 0) {
        final target = Duration(milliseconds: (clamped * totalMs).round());
        await _player.seek(target);
        if (mounted) {
          setState(() {
            _position = target;
            _scrubRatio = null;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _scrubRatio = null);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String get _speedLabel => _speed == 1.5 ? '1.5x' : '${_speed.toInt()}x';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = widget.isMine ? c.onPrimary : c.textPrimary;
    final playedColor = widget.isMine ? const Color(0xFF53BDEB) : c.primary;
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final progress =
        _scrubRatio ?? (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    return SizedBox(
      width: 248,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: _toggle,
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 30,
                color: fg.withValues(alpha: 0.92),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.title != null && widget.title!.trim().isNotEmpty) ...[
                  Text(
                    widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Builder(
                  builder: (ctx) {
                    const double w = 208.0;
                    return Listener(
                      onPointerDown: (_) =>
                          widget.onWaveformInteractChanged?.call(true),
                      onPointerUp: (_) =>
                          widget.onWaveformInteractChanged?.call(false),
                      onPointerCancel: (_) =>
                          widget.onWaveformInteractChanged?.call(false),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => _updateScrub(d.localPosition.dx / w),
                        onTapUp: (d) => _commitScrub(d.localPosition.dx / w),
                        onHorizontalDragStart: (d) =>
                            _updateScrub(d.localPosition.dx / w),
                        onHorizontalDragUpdate: (d) =>
                            _updateScrub(d.localPosition.dx / w),
                        onHorizontalDragEnd: (_) =>
                            _commitScrub(_scrubRatio ?? progress),
                        child: SizedBox(
                          height: 30,
                          width: w,
                          child: CustomPaint(
                            painter: _AudioBarsWaveformPainter(
                              progress: progress,
                              seed: widget.url.hashCode,
                              activeColor: playedColor,
                              inactiveColor: fg.withValues(alpha: 0.28),
                            ),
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
                      style: context.text.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: fg.withValues(alpha: 0.72),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _cycleSpeed,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: widget.isMine
                              ? Colors.black.withValues(alpha: 0.18)
                              : c.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          _speedLabel,
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: widget.isMine ? c.onPrimary : c.primary,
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

class _AudioBarsWaveformPainter extends CustomPainter {
  final double progress;
  final int seed;
  final Color activeColor;
  final Color inactiveColor;

  _AudioBarsWaveformPainter({
    required this.progress,
    required this.seed,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const barCount = 34;
    final spacing = size.width / barCount;
    final dotX = (size.width * progress).clamp(4.5, size.width - 4.5);

    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final inactivePaint = Paint()
      ..color = inactiveColor
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < barCount; i++) {
      final x = i * spacing + spacing * 0.5;
      final wave = (math.sin(i * 0.85 + (seed % 19)) *
              math.cos(i * 0.42 + (seed % 11)))
          .abs();
      final barHeight = (3.5 + wave * (size.height - 6.0)).clamp(3.5, size.height - 2.0);
      final paint = x <= dotX ? activePaint : inactivePaint;
      canvas.drawLine(
        Offset(x, midY - barHeight / 2),
        Offset(x, midY + barHeight / 2),
        paint,
      );
    }

    canvas.drawCircle(
      Offset(dotX, midY),
      4.5,
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _AudioBarsWaveformPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.seed != seed;
}

class ChatComposerBar extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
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
  final bool flatTopBorder;

  const ChatComposerBar({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hintText,
    required this.sending,
    this.replyTo,
    required this.onCancelReply,
    required this.onSendText,
    required this.onSendMedia,
    this.flatTopBorder = true,
  });

  @override
  State<ChatComposerBar> createState() => _ChatComposerBarState();
}

class _ChatComposerBarState extends State<ChatComposerBar> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  FocusNode? _ownedFocusNode;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  bool _recording = false;
  bool _recordPaused = false;
  bool _composerFocused = false;
  bool _hasText = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  StreamSubscription<Amplitude>? _ampSub;
  final List<double> _waveBars = List<double>.filled(32, 0.12, growable: true);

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
    _effectiveFocusNode.addListener(_onFocusChanged);
    _previewStateSub = _previewPlayer.onPlayerStateChanged.listen((s) {
      if (mounted) {
        setState(() => _playingPreview = s == PlayerState.playing);
      }
    });
  }

  void _onFocusChanged() {
    final focused = _effectiveFocusNode.hasFocus;
    if (focused != _composerFocused && mounted) {
      setState(() => _composerFocused = focused);
    }
  }

  @override
  void didUpdateWidget(covariant ChatComposerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      (oldWidget.focusNode ?? _ownedFocusNode)?.removeListener(_onFocusChanged);
      _effectiveFocusNode.addListener(_onFocusChanged);
    }
    if (widget.replyTo != null && widget.replyTo?.id != oldWidget.replyTo?.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _effectiveFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _effectiveFocusNode.removeListener(_onFocusChanged);
    _recordTimer?.cancel();
    _ampSub?.cancel();
    _previewStateSub?.cancel();
    _previewPlayer.dispose();
    _recorder.dispose();
    _ownedFocusNode?.dispose();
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
      final allowed = await PermissionRationaleService.confirmIfNeeded(
        context,
        AppPermissionKind.microphone,
      );
      if (!allowed || !mounted) return;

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
      ChatSoundService.instance.playRecordStart();

      _recordTimer?.cancel();
      _ampSub?.cancel();
      _recordSeconds = 0;
      _waveBars.fillRange(0, _waveBars.length, 0.16);

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && !_recordPaused) setState(() => _recordSeconds++);
      });

      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 90))
          .listen((amp) {
            if (!mounted || _recordPaused) return;
            final db = amp.current.isFinite ? amp.current : -45.0;
            final norm = ((db + 50.0) / 50.0).clamp(0.10, 1.0);
            setState(() {
              _waveBars.removeAt(0);
              _waveBars.add(norm);
            });
          });

      if (mounted) {
        setState(() {
          _recording = true;
          _recordPaused = false;
          _pendingVoiceBytes = null;
          _pendingMedia = null;
        });
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _togglePauseRecording() async {
    try {
      if (_recordPaused) {
        await _recorder.resume();
      } else {
        await _recorder.pause();
      }
      if (mounted) setState(() => _recordPaused = !_recordPaused);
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
        _recordPaused = false;
        _recordSeconds = 0;
      });
    }
  }

  /// Arrête l'enregistrement et envoie directement le message vocal.
  Future<void> _finishAndSendVoice() async {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    final durationMs = (_recordSeconds.clamp(1, 600)) * 1000;
    try {
      final path = await _recorder.stop();
      ChatSoundService.instance.playRecordStop();
      if (mounted) {
        setState(() {
          _recording = false;
          _recordPaused = false;
          _recordSeconds = 0;
        });
      }
      if (path == null || path.isEmpty) return;

      final bytes = await XFile(path).readAsBytes();
      if (bytes.isEmpty) return;

      await widget.onSendMedia(
        bytes: bytes,
        fileName: 'vocal_${DateTime.now().millisecondsSinceEpoch}.m4a',
        messageType: 'voice',
        contentType: 'audio/mp4',
        durationMs: durationMs,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tRead('social_chat.voice_sent')),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _recording = false;
          _recordPaused = false;
        });
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _togglePreviewPlayback() async {
    if (_pendingVoiceBytes == null) return;
    if (_playingPreview) {
      await _previewPlayer.pause();
    } else {
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        try {
          await _previewPlayer.setAudioContext(
            _ChatAudioPlayerTileState._voiceAudioContext,
          );
        } catch (_) {}
      }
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
      final allowed = await PermissionRationaleService.confirmIfNeeded(
        context,
        AppPermissionKind.files,
      );
      if (!allowed || !mounted) return;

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
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.colors;
        final isDesktop = ctx.isDesktop;

        Widget optionCard({
          required IconData icon,
          required Color color,
          required String title,
          required String subtitle,
          required VoidCallback onTap,
        }) {
          return Material(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.button),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: color, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: ctx.text.titleSmall?.copyWith(fontSize: 14.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: ctx.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final sheet = Container(
          margin: isDesktop
              ? const EdgeInsets.only(bottom: 16, left: 16, right: 16)
              : EdgeInsets.zero,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          decoration: BoxDecoration(
            color: c.cardSurface,
            borderRadius: isDesktop
                ? BorderRadius.circular(AppRadius.sheet)
                : const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.sheet),
                  ),
            border: Border.all(color: c.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.divider,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  ctx.tRead('social_chat.attach_sheet_title'),
                  style: ctx.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              optionCard(
                icon: Icons.image_rounded,
                color: c.primary,
                title: ctx.tRead('social_chat.attach_image'),
                subtitle: ctx.tRead('social_chat.attach_image_sub'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndStage('image');
                },
              ),
              const SizedBox(height: 10),
              optionCard(
                icon: Icons.insert_drive_file_rounded,
                color: c.warning,
                title: ctx.tRead('social_chat.attach_document'),
                subtitle: ctx.tRead('social_chat.attach_document_sub'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndStage('document');
                },
              ),
            ],
          ),
        );

        if (isDesktop) {
          return Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: sheet,
            ),
          );
        }
        return sheet;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final minStr = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final secStr = (_recordSeconds % 60).toString().padLeft(2, '0');
    final voiceSecs = (_pendingVoiceDurationMs / 1000).round();
    final voiceStr =
        '${voiceSecs ~/ 60}:${(voiceSecs % 60).toString().padLeft(2, '0')}';

    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape &&
            widget.replyTo != null) {
          widget.onCancelReply();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        decoration: BoxDecoration(
          color: c.cardSurface,
          border: widget.flatTopBorder
              ? Border(top: BorderSide(color: c.border))
              : Border.all(color: c.border),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.sending)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          backgroundColor: c.subtleSurface,
                          valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.t('social_chat.sending_in_progress'),
                        style: context.text.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              if (widget.replyTo != null && _recording)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: c.primaryContainer),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(width: 3.5, color: c.primary),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  7,
                                  4,
                                  7,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            context.t(
                                              'social_chat.reply_to_sender',
                                              {
                                                'name':
                                                    widget.replyTo!.senderName,
                                              },
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color: c.primary,
                                                ),
                                          ),
                                          Text(
                                            widget.replyTo!.shortPreview,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                                  color: c.textPrimary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: widget.onCancelReply,
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_pendingMedia != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.primaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.28),
                    ),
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
                            color: c.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _pendingMedia!.messageType == 'audio'
                                ? Icons.audiotrack_rounded
                                : (_pendingMedia!.fileName
                                          .toLowerCase()
                                          .endsWith('.pdf')
                                      ? Icons.picture_as_pdf_rounded
                                      : Icons.insert_drive_file_rounded),
                            color: c.primary,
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
                              style: context.text.titleSmall?.copyWith(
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
                              style: context.text.labelSmall?.copyWith(
                                color: c.textSecondary,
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
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: c.textSecondary,
                        ),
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
                    color: c.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: c.success.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: c.success,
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
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              context.t('social_chat.voice_preview_hint'),
                              style: context.text.labelSmall?.copyWith(
                                color: c.textSecondary,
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
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: c.error,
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
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                      child: Row(
                        children: [
                          Text(
                            '$minStr:$secStr',
                            style: context.text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: SizedBox(
                              height: 30,
                              child: CustomPaint(
                                painter: _LiveBarsWavePainter(
                                  bars: List<double>.from(_waveBars),
                                  color: _recordPaused
                                      ? c.textDisabled
                                      : c.textPrimary.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Tooltip(
                          message: context.t('common.cancel'),
                          child: Material(
                            color: c.error.withValues(alpha: 0.14),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _cancelRecording,
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  color: c.error,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Material(
                              color: c.subtleSurface,
                              shape: StadiumBorder(
                                side: BorderSide(color: c.border),
                              ),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: _togglePauseRecording,
                                child: SizedBox(
                                  height: 46,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        _recordPaused
                                            ? Icons.mic_rounded
                                            : Icons.pause_rounded,
                                        size: 21,
                                        color: c.textPrimary,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _recordPaused
                                            ? context.t(
                                                'social_chat.voice_resume',
                                              )
                                            : context.t(
                                                'social_chat.voice_pause',
                                              ),
                                        style: context.text.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: widget.sending
                              ? null
                              : _finishAndSendVoice,
                          style: FilledButton.styleFrom(
                            backgroundColor: isDark
                                ? Color.lerp(c.cardSurface, c.primary, 0.72)!
                                : c.primary,
                            foregroundColor: c.onPrimary,
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(46, 46),
                          ),
                          child: const Icon(Icons.send_rounded, size: 20),
                        ),
                      ],
                    ),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        decoration: BoxDecoration(
                          color: c.subtleSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _composerFocused
                                ? c.primary.withValues(
                                    alpha: isDark ? 0.55 : 0.80,
                                  )
                                : c.border,
                            width: _composerFocused ? 1.3 : 1.0,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.replyTo != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.black.withValues(alpha: 0.24)
                                          : c.cardSurface,
                                    ),
                                    child: IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                            width: 3.5,
                                            color: c.primary,
                                          ),
                                          Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    10,
                                                    7,
                                                    4,
                                                    7,
                                                  ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          widget
                                                              .replyTo!
                                                              .senderName,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: context
                                                              .text
                                                              .labelSmall
                                                              ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color:
                                                                    c.primary,
                                                              ),
                                                        ),
                                                        Text(
                                                          widget
                                                              .replyTo!
                                                              .shortPreview,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: context
                                                              .text
                                                              .bodySmall
                                                              ?.copyWith(
                                                                color: c
                                                                    .textSecondary,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    onPressed:
                                                        widget.onCancelReply,
                                                    icon: Icon(
                                                      Icons.close_rounded,
                                                      size: 18,
                                                      color: c.textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: widget.controller,
                                    focusNode: _effectiveFocusNode,
                                    minLines: 1,
                                    maxLines: 5,
                                    textInputAction: TextInputAction.send,
                                    onSubmitted: (v) {
                                      if (v.trim().isNotEmpty &&
                                          !widget.sending) {
                                        widget.onSendText(v.trim());
                                      }
                                    },
                                    decoration: InputDecoration(
                                      hintText: widget.hintText,
                                      filled: false,
                                      fillColor: Colors.transparent,
                                      hoverColor: Colors.transparent,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      focusedErrorBorder: InputBorder.none,
                                      contentPadding:
                                          const EdgeInsets.fromLTRB(
                                            16,
                                            11,
                                            6,
                                            11,
                                          ),
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message: context.t(
                                    'social_chat.attach_tooltip',
                                  ),
                                  child: IconButton(
                                    onPressed: widget.sending
                                        ? null
                                        : _openAttachmentSheet,
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.all(10),
                                    icon: Transform.rotate(
                                      angle: -0.6,
                                      child: Icon(
                                        Icons.attach_file_rounded,
                                        size: 21,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: _hasText
                          ? FilledButton(
                              onPressed: widget.sending
                                  ? null
                                  : () => widget.onSendText(
                                      widget.controller.text.trim(),
                                    ),
                              style: FilledButton.styleFrom(
                                backgroundColor: isDark
                                    ? Color.lerp(c.cardSurface, c.primary, 0.72)!
                                    : c.primary,
                                foregroundColor: c.onPrimary,
                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(46, 46),
                              ),
                              child: widget.sending
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: c.onPrimary,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded, size: 20),
                            )
                          : FilledButton(
                              onPressed: widget.sending
                                  ? null
                                  : _startRecording,
                              style: FilledButton.styleFrom(
                                backgroundColor: isDark
                                    ? Color.lerp(c.cardSurface, c.primary, 0.72)!
                                    : c.primary,
                                foregroundColor: c.onPrimary,
                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(46, 46),
                              ),
                              child: const Icon(Icons.mic_rounded, size: 21),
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
}

class _LiveBarsWavePainter extends CustomPainter {
  final List<double> bars;
  final Color color;

  _LiveBarsWavePainter({required this.bars, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final count = bars.length;
    if (count == 0) return;
    final spacing = size.width / count;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < count; i++) {
      final x = i * spacing + spacing * 0.5;
      final amp = (bars[i] * size.height * 0.92).clamp(3.0, size.height - 2.0);
      canvas.drawLine(
        Offset(x, midY - amp / 2),
        Offset(x, midY + amp / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiveBarsWavePainter oldDelegate) => true;
}

class _EmojiCategoryDef {
  final IconData icon;
  final String labelKey;
  final List<String> emojis;

  const _EmojiCategoryDef({
    required this.icon,
    required this.labelKey,
    required this.emojis,
  });
}

const List<_EmojiCategoryDef> _kEmojiCategories = [
  _EmojiCategoryDef(
    icon: Icons.access_time_rounded,
    labelKey: 'social_chat.frequent_reactions',
    emojis: [
      '😂', '❤️', '👍', '🔥', '🙏', '😍', '😅', '😮',
      '😢', '💯', '👏', '🎉', '🤔', '😎', '✅', '❌',
      '👀', '🥺', '😁', '🤩', '💪', '🙌', '✨', '🚀',
      '🤝', '👌', '✌️', '🫡', '🤓', '🧠', '⚡', '🏆',
    ],
  ),
  _EmojiCategoryDef(
    icon: Icons.sentiment_satisfied_alt_rounded,
    labelKey: 'social_chat.reaction_cat_faces',
    emojis: [
      '😀', '😃', '😄', '😁', '😆', '😅', '🤣', '😂',
      '🙂', '😉', '😊', '😇', '🥰', '😍', '🤩', '😘',
      '😋', '😜', '🤪', '🤨', '🧐', '🤓', '😎', '🥳',
      '😏', '😒', '😔', '😕', '😟', '🥺', '😢', '😭',
      '😤', '😠', '🤯', '😳', '😱', '🤔', '🫡', '😴',
    ],
  ),
  _EmojiCategoryDef(
    icon: Icons.front_hand_rounded,
    labelKey: 'social_chat.reaction_cat_gestures',
    emojis: [
      '👍', '👎', '👌', '🤌', '✌️', '🤞', '🤟', '🤘',
      '🤙', '👈', '👉', '👆', '👇', '☝️', '👋', '🤚',
      '🖐️', '✋', '👏', '🙌', '🫶', '🤝', '🙏', '💪',
      '✍️', '🫂', '🤦', '🤷', '🙋', '🙆', '💁', '🙇',
    ],
  ),
  _EmojiCategoryDef(
    icon: Icons.favorite_rounded,
    labelKey: 'social_chat.reaction_cat_hearts',
    emojis: [
      '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
      '🤎', '💔', '❤️‍🔥', '❤️‍🩹', '💕', '💞', '💓', '💗',
      '💖', '💘', '💝', '💟', '❣️', '💋', '🫂', '🥰',
    ],
  ),
  _EmojiCategoryDef(
    icon: Icons.school_rounded,
    labelKey: 'social_chat.reaction_cat_study',
    emojis: [
      '📚', '📖', '📝', '✏️', '🖊️', '🎓', '🏫', '💡',
      '🧠', '💻', '🖥️', '📱', '🔬', '🧪', '📐', '📏',
      '📊', '📈', '🗂️', '📌', '📍', '⏰', '🎯', '🏆',
      '🥇', '🥈', '🥉', '🚀', '🧩', '⚙️', '🔑', '📣',
    ],
  ),
  _EmojiCategoryDef(
    icon: Icons.auto_awesome_rounded,
    labelKey: 'social_chat.reaction_cat_symbols',
    emojis: [
      '✅', '❌', '❗', '❓', '💯', '🔥', '⭐', '🌟',
      '✨', '⚡', '💥', '💫', '🎉', '🎊', '🎈', '🔔',
      '💬', '💭', '👀', '🎵', '🎶', '☀️', '🌙', '🌈',
      '🇨🇲', '🇫🇷', '🇬🇧', '🌍', '💎', '👑', '🕊️', '🛡️',
    ],
  ),
];

class _EmojiReactionPickerSheet extends StatefulWidget {
  final Map<String, List<String>> reactions;
  final String myUid;
  final ValueChanged<String> onSelect;

  const _EmojiReactionPickerSheet({
    required this.reactions,
    required this.myUid,
    required this.onSelect,
  });

  @override
  State<_EmojiReactionPickerSheet> createState() =>
      _EmojiReactionPickerSheetState();
}

class _EmojiReactionPickerSheetState extends State<_EmojiReactionPickerSheet> {
  int _catIndex = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDesktop = context.isDesktop;
    final activeCat = _kEmojiCategories[_catIndex];

    return Container(
      margin: isDesktop
          ? const EdgeInsets.only(bottom: 16, left: 16, right: 16)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: isDesktop
            ? BorderRadius.circular(AppRadius.sheet)
            : const BorderRadius.vertical(
                top: Radius.circular(AppRadius.sheet),
              ),
        border: Border.all(color: c.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: c.divider,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.t('social_chat.default_reactions'),
              style: context.text.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: kDefaultChatEmojis.map((emoji) {
                final already = hasUserChatReaction(
                  widget.reactions,
                  widget.myUid,
                  emoji,
                );
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => widget.onSelect(emoji),
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: already ? c.primaryContainer : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: already ? Border.all(color: c.primary) : null,
                    ),
                    child: Text(
                      emoji,
                      style: const TextStyle(
                        fontSize: 28,
                        fontFamilyFallback: AppTypography.emojiFontFallback,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: c.divider),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.t(activeCat.labelKey),
              style: context.text.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 230,
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: activeCat.emojis.length,
              itemBuilder: (_, i) {
                final emoji = activeCat.emojis[i];
                final already = hasUserChatReaction(
                  widget.reactions,
                  widget.myUid,
                  emoji,
                );
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => widget.onSelect(emoji),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: already ? c.primaryContainer : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: already ? Border.all(color: c.primary) : null,
                    ),
                    child: Text(
                      emoji,
                      style: const TextStyle(
                        fontSize: 24,
                        fontFamilyFallback: AppTypography.emojiFontFallback,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(height: 1, color: c.divider),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_kEmojiCategories.length, (idx) {
                final cat = _kEmojiCategories[idx];
                final selected = idx == _catIndex;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _catIndex = idx),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? c.primaryContainer : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      cat.icon,
                      size: 20,
                      color: selected ? c.primary : c.textSecondary,
                    ),
                  ),
                );
              }),
            ),
          ),
          SizedBox(height: isDesktop ? 4 : 8),
        ],
      ),
    );
  }
}
