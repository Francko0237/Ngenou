import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/chat_media_service.dart';
import '../../../core/services/permission_rationale_service.dart';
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
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.colors;
        final isDesktop = ctx.isDesktop;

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
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  ctx.tRead('social_chat.more_reactions_title'),
                  style: ctx.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: kExtendedChatEmojis.map((emoji) {
                      final already = hasUserChatReaction(
                        widget.message.reactions,
                        widget.myUid,
                        emoji,
                      );
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(ctx);
                          widget.onToggleReaction(emoji);
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: already
                                ? c.primaryContainer
                                : c.subtleSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: already ? c.primary : c.border,
                            ),
                          ),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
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

  void _showActionsSheet(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
              color: c.elevatedSurface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: c.border),
              boxShadow: AppShadows.desktopDialog(isDark: isDark),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...kDefaultChatEmojis.map((emoji) {
                      final already = hasUserChatReaction(
                        widget.message.reactions,
                        widget.myUid,
                        emoji,
                      );
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          Navigator.pop(ctx);
                          widget.onToggleReaction(emoji);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: already
                                ? c.primaryContainer
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 23),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(width: 4),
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
                Divider(height: 16, color: c.divider),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => widget.onReply(),
                        );
                      },
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: Text(
                        ctx.tRead('social_chat.reply_to_this_message'),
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

        final bubble = GestureDetector(
          onLongPress: () => _showActionsSheet(context),
          onSecondaryTap: () => _showActionsSheet(context),
          child: Container(
            constraints: BoxConstraints(maxWidth: maxBubbleWidth),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: _isMine ? myBubbleBg : c.cardSurface,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(_isMine ? 18 : 4),
                bottomRight: Radius.circular(_isMine ? 4 : 18),
              ),
              border: _isMine
                  ? (isDark
                        ? Border.all(
                            color: c.primary.withValues(alpha: 0.32),
                          )
                        : null)
                  : Border.all(color: c.border),
              boxShadow: (_isMine || isDark) ? null : AppShadows.cardLight(),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showSenderName && !_isMine) ...[
                  GestureDetector(
                    onTap: widget.onTapSender,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 3),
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
                              ? Colors.black.withValues(alpha: 0.16)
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
                                    ? c.onPrimary.withValues(alpha: 0.85)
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
                                                  alpha: 0.85,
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
                _buildContent(context),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      timeStr,
                      style: context.text.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: _isMine
                            ? c.onPrimary.withValues(alpha: 0.78)
                            : c.textSecondary,
                      ),
                    ),
                    if (_isMine) ...[
                      const SizedBox(width: 5),
                      if (message.isSending)
                        Icon(
                          Icons.schedule_rounded,
                          size: 13.5,
                          color: c.onPrimary.withValues(alpha: 0.72),
                        )
                      else if (message.isRead)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Icon(
                            Icons.done_all_rounded,
                            size: 14,
                            color: Color(0xFF7DF9FF),
                          ),
                        )
                      else if (message.isDelivered)
                        Icon(
                          Icons.done_all_rounded,
                          size: 15,
                          color: c.onPrimary.withValues(alpha: 0.78),
                        )
                      else
                        Icon(
                          Icons.done_rounded,
                          size: 15,
                          color: c.onPrimary.withValues(alpha: 0.78),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );

        final swipeProgress = (_dragOffset / _kSwipeThreshold).clamp(0.0, 1.0);

        final rowContent = Align(
          alignment: _isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(bottom: hasReactions ? 10 : 6),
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
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: message.reactions.entries
                          .where((e) => e.value.isNotEmpty)
                          .map((e) {
                            final mine = e.value.contains(widget.myUid);
                            return GestureDetector(
                              onTap: () => widget.onToggleReaction(e.key),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? c.primaryContainer
                                      : c.cardSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: mine ? c.primary : c.border,
                                  ),
                                ),
                                child: Text(
                                  '${e.key} ${e.value.length}',
                                  style: context.text.labelSmall?.copyWith(
                                    color: mine ? c.primary : c.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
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

  Widget _buildContent(BuildContext context) {
    final c = context.colors;
    final message = widget.message;
    final textColor = _isMine ? c.onPrimary : c.textPrimary;

    switch (message.messageType) {
      case 'image':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.mediaUrl != null)
              GestureDetector(
                onTap: () => FullScreenImageViewer.show(
                  context,
                  imageProvider: NetworkImage(message.mediaUrl!),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: Image.network(
                      message.mediaUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: _isMine
                              ? c.onPrimary.withValues(alpha: 0.78)
                              : c.textSecondary,
                        ),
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
                style: context.text.bodyMedium?.copyWith(
                  fontSize: 14.5,
                  color: textColor,
                  height: 1.38,
                ),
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
            } else {
              await launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
            }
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
              ? context.t('social_chat.media_voice')
              : (message.mediaName ??
                    context.t('social_chat.media_audio_fallback')),
          durationMs: message.mediaDurationMs,
          isMine: _isMine,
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
    final c = context.colors;
    final fg = widget.isMine ? c.onPrimary : c.textPrimary;
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final progress = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    return SizedBox(
      width: 248,
      child: Row(
        children: [
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: widget.isMine
                  ? c.onPrimary.withValues(alpha: 0.22)
                  : c.primaryContainer,
              foregroundColor: widget.isMine ? c.onPrimary : c.primary,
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
                  style: context.text.labelMedium?.copyWith(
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
                      style: context.text.labelSmall?.copyWith(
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
                              ? c.onPrimary.withValues(alpha: 0.22)
                              : c.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          _speedLabel,
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 10.5,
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
  void didUpdateWidget(covariant ChatComposerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.replyTo != null && widget.replyTo?.id != oldWidget.replyTo?.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _effectiveFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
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
              if (widget.replyTo != null)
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: c.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.error.withValues(alpha: 0.22)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.t('common.cancel'),
                        onPressed: _cancelRecording,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: c.error,
                        ),
                      ),
                      Icon(
                        Icons.fiber_manual_record_rounded,
                        color: c.error,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$minStr:$secStr',
                        style: context.text.labelLarge?.copyWith(
                          color: c.textPrimary,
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
                              color: c.primary,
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
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Tooltip(
                        message: context.t('social_chat.attach_tooltip'),
                        child: Material(
                          color: c.subtleSurface,
                          shape: CircleBorder(
                            side: BorderSide(color: c.border),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: widget.sending ? null : _openAttachmentSheet,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Icon(
                                Icons.add_rounded,
                                size: 20,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _effectiveFocusNode,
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
                          fillColor: c.subtleSurface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(color: c.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(color: c.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(
                              color: c.primary.withValues(
                                alpha: isDark ? 0.60 : 1.0,
                              ),
                              width: 1.5,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 11,
                          ),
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
                                padding: const EdgeInsets.all(12),
                                minimumSize: const Size(44, 44),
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
                                  : const Icon(Icons.send_rounded, size: 19),
                            )
                          : FilledButton.tonal(
                              onPressed: widget.sending ? null : _startRecording,
                              style: FilledButton.styleFrom(
                                backgroundColor: c.primaryContainer,
                                foregroundColor: c.primary,
                                shape: const CircleBorder(),
                                padding: const EdgeInsets.all(12),
                                minimumSize: const Size(44, 44),
                              ),
                              child: const Icon(Icons.mic_rounded, size: 20),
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
