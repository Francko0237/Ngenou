import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/social_post.dart';
import '../../../core/services/adaptive_feed_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/theme/ngenou_theme_ext.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/app_popup_menu.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../post_comments_sheet.dart';
import '../post_composer_page.dart';
import '../public_profile_page.dart';
import 'post_action_bar.dart';
import 'post_card.dart';
import 'post_type_badge.dart';

class SocialPostCard extends StatefulWidget {
  final SocialPost post;
  final bool dataSaverMode;
  final String? adaptiveReason;
  final ValueChanged<SocialPost>? onPostUpdated;
  final VoidCallback? onPostRemoved;
  final ValueChanged<String>? onAuthorBlocked;
  final VoidCallback? onLessOfTopic;

  const SocialPostCard({
    super.key,
    required this.post,
    this.dataSaverMode = false,
    this.adaptiveReason,
    this.onPostUpdated,
    this.onPostRemoved,
    this.onAuthorBlocked,
    this.onLessOfTopic,
  });

  @override
  State<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends State<SocialPostCard> {
  late SocialPost _post;
  bool _loadImageAnyway = false;
  bool _expandedBody = false;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
  }

  @override
  void didUpdateWidget(covariant SocialPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) {
      _post = widget.post;
    }
  }

  bool get _isMine => AuthService.currentUser?.id == _post.authorId;

  Future<void> _react(ReactionType target) async {
    if (!requireOnline(context)) return;
    final prev = _post.myReaction;
    final removing = prev == target;
    final delta = removing ? -1 : (prev == null ? 1 : 0);

    if (!removing) {
      ChatSoundService.instance.playUseful();
    }

    setState(() {
      _post = _post.copyWith(
        myReaction: removing ? null : target,
        clearMyReaction: removing,
        reactionsCount: (_post.reactionsCount + delta).clamp(0, 999999),
      );
    });
    widget.onPostUpdated?.call(_post);

    try {
      await SocialPostsService.setReaction(
        postId: _post.id,
        current: prev,
        target: target,
      );
      if (!removing) {
        await AdaptiveFeedService.recordInteraction(_post.postType, delta: 1.0);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _post = widget.post);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _toggleSave() async {
    if (!requireOnline(context)) return;
    final prev = _post.isSaved;
    setState(() => _post = _post.copyWith(isSaved: !prev));
    widget.onPostUpdated?.call(_post);

    try {
      await SocialPostsService.toggleSavePost(
        postId: _post.id,
        currentlySaved: prev,
        postForCache: _post,
      );
      if (!prev) {
        await AdaptiveFeedService.recordInteraction(_post.postType, delta: 1.5);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _post = _post.copyWith(isSaved: prev));
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _openComments() async {
    final newCount = await showAppModalBottomSheet<int>(
      context: context,
      builder: (_) => PostCommentsSheet(post: _post),
    );
    if (newCount != null && mounted) {
      setState(() => _post = _post.copyWith(commentsCount: newCount));
      widget.onPostUpdated?.call(_post);
    }
  }

  String _postTypeLabelRead(BuildContext context, PostType type) {
    return switch (type) {
      PostType.question => context.tRead('social_posts.type_question'),
      PostType.discovery => context.tRead('social_posts.type_discovery'),
      PostType.projectShowcase => context.tRead('social_posts.type_project_showcase'),
      PostType.discussion => context.tRead('social_posts.type_discussion'),
    };
  }

  Future<void> _reportPost() async {
    if (!requireOnline(context)) return;
    String selectedReason = 'Contenu inapproprié';
    final detailsCtrl = TextEditingController();
    final reasons = <MapEntry<String, String>>[
      MapEntry(
        'Contenu inapproprié',
        context.tRead('social_posts.report_reason_inappropriate'),
      ),
      MapEntry(
        'Information fausse / trompeuse',
        context.tRead('social_posts.report_reason_misleading'),
      ),
      MapEntry(
        'Harcèlement ou propos toxiques',
        context.tRead('social_posts.report_reason_harassment'),
      ),
      MapEntry(
        'Spam / Publicité',
        context.tRead('social_posts.report_reason_spam'),
      ),
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(ctx.tRead('social_posts.report_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                items: reasons
                    .map(
                      (r) => DropdownMenuItem(
                        value: r.key,
                        child: Text(r.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedReason = v);
                },
                decoration: InputDecoration(
                  labelText: ctx.tRead('social_posts.report_reason_label'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailsCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: ctx.tRead('social_posts.report_details_label'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tRead('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tRead('social_posts.report_action')),
            ),
          ],
        ),
      ),
    );
    final details = detailsCtrl.text;
    detailsCtrl.dispose();

    if (confirmed != true) return;
    try {
      await SocialPostsService.reportContent(
        targetType: 'post',
        targetId: _post.id,
        reason: selectedReason,
        details: details,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_posts.report_sent_snack'),
        );
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _blockAuthor() async {
    if (!requireOnline(context)) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          ctx.tRead('social_posts.block_title', {'name': _post.authorName}),
        ),
        content: Text(ctx.tRead('social_posts.block_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('social_posts.block_action')),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await SocialPostsService.blockUser(_post.authorId);
    widget.onAuthorBlocked?.call(_post.authorId);
  }

  Future<void> _showWhyThisPost() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_posts.why_title')),
        content: Text(
          widget.adaptiveReason ??
              ctx.tRead('social_posts.why_default_reason'),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await AdaptiveFeedService.muteTopic(_post.postType.value);
              if (ctx.mounted) Navigator.pop(ctx);
              widget.onLessOfTopic?.call();
            },
            child: Text(
              ctx.tRead('social_posts.less_of_topic', {
                'topic': _postTypeLabelRead(ctx, _post.postType),
              }),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tRead('social_posts.understood')),
          ),
        ],
      ),
    );
  }

  void _showUndoSnackBar({
    required ScaffoldMessengerState messenger,
    required String message,
    required Future<void> Function() onUndo,
  }) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(message),
        action: SnackBarAction(
          label: AppL10n.tr('common.cancel'),
          onPressed: () {
            onUndo();
          },
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 3), () {
      messenger.hideCurrentSnackBar();
    });
  }

  Future<void> _hidePost() async {
    final messenger = ScaffoldMessenger.of(context);
    await SocialPostsService.hidePostForMe(_post.id);
    widget.onPostRemoved?.call();
    if (mounted) {
      _showUndoSnackBar(
        messenger: messenger,
        message: context.tRead('social_posts.post_hidden_snack'),
        onUndo: () async {
          await SocialPostsService.unhidePostForMe(_post.id);
          widget.onPostRemoved?.call();
        },
      );
    }
  }

  Future<void> _deleteMyPost() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_posts.delete_confirm_title')),
        content: Text(ctx.tRead('social_posts.delete_confirm_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('common.delete')),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await SocialPostsService.deletePost(_post.id);
    widget.onPostRemoved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.ngenouTokens;
    final isLongBody = _post.body.length > 180 || '\n'.allMatches(_post.body).length >= 3;

    return PostCard(
      onTap: _openComments,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PublicProfilePage(
                        userId: _post.authorId,
                        initialName: _post.authorName,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      UserAvatar(
                        name: _post.authorName,
                        avatarUrl: _post.authorAvatarUrl,
                        radius: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    _post.authorName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ),
                                if (_post.authorVerified) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 15,
                                    color: tokens.discoveryColor,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Text(
                                  _formatDate(context, _post.createdAt),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: tokens.mutedText,
                                  ),
                                ),
                                if (_post.audience == PostAudience.private) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    size: 12,
                                    color: tokens.mutedText,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    context.t('social_posts.audience_private'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: tokens.mutedText,
                                    ),
                                  ),
                                ] else if (_post.audience ==
                                    PostAudience.friends) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.group_outlined,
                                    size: 12,
                                    color: tokens.mutedText,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    context.t('social_posts.audience_friends'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: tokens.mutedText,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PostTypeBadge(postType: _post.postType),
              const SizedBox(width: 2),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: tokens.mutedText,
                ),
                onSelected: (v) {
                  if (v == 'why') _showWhyThisPost();
                  if (v == 'less') {
                    final messenger = ScaffoldMessenger.of(context);
                    AdaptiveFeedService.muteTopic(_post.postType.value).then((_) {
                      widget.onLessOfTopic?.call();
                      if (mounted) {
                        _showUndoSnackBar(
                          messenger: messenger,
                          message: context.tRead(
                            'social_posts.topic_muted_snack',
                            {
                              'topic': _postTypeLabelRead(
                                context,
                                _post.postType,
                              ),
                            },
                          ),
                          onUndo: () async {
                            await AdaptiveFeedService.unmuteTopic(
                              _post.postType.value,
                            );
                            widget.onLessOfTopic?.call();
                          },
                        );
                      }
                    });
                  }
                  if (v == 'hide') _hidePost();
                  if (v == 'delete') _deleteMyPost();
                  if (v == 'report') _reportPost();
                  if (v == 'block') _blockAuthor();
                },
                itemBuilder: (menuCtx) => [
                  if (widget.adaptiveReason != null)
                    appPopupMenuItem(
                      context: menuCtx,
                      value: 'why',
                      icon: Icons.info_outline_rounded,
                      label: menuCtx.tRead('social_posts.menu_why'),
                    ),
                  appPopupMenuItem(
                    context: menuCtx,
                    value: 'less',
                    icon: Icons.thumb_down_off_alt_rounded,
                    label: menuCtx.tRead('social_posts.less_of_topic', {
                      'topic': _postTypeLabelRead(menuCtx, _post.postType),
                    }),
                  ),
                  appPopupMenuItem(
                    context: menuCtx,
                    value: 'hide',
                    icon: Icons.visibility_off_outlined,
                    label: menuCtx.tRead('social_posts.menu_hide'),
                  ),
                  if (_isMine) ...[
                    appPopupDivider(menuCtx),
                    appPopupMenuItem(
                      context: menuCtx,
                      value: 'delete',
                      icon: Icons.delete_outline_rounded,
                      label: menuCtx.tRead('social_posts.menu_delete'),
                      destructive: true,
                    ),
                  ],
                  if (!_isMine) ...[
                    appPopupDivider(menuCtx),
                    appPopupMenuItem(
                      context: menuCtx,
                      value: 'report',
                      icon: Icons.flag_outlined,
                      label: menuCtx.tRead('social_posts.report_action'),
                      destructive: true,
                    ),
                    appPopupMenuItem(
                      context: menuCtx,
                      value: 'block',
                      icon: Icons.block_rounded,
                      label: menuCtx.tRead('social_posts.menu_block_user'),
                      destructive: true,
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (_post.title != null && _post.title!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _post.title!,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _post.body,
            maxLines: _expandedBody ? null : 4,
            overflow: _expandedBody ? TextOverflow.visible : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.2,
              fontWeight: FontWeight.w400,
              height: 1.5,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.9)
                  : const Color(0xFF1E293B),
            ),
          ),
          if (isLongBody)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: GestureDetector(
                onTap: () => setState(() => _expandedBody = !_expandedBody),
                child: Text(
                  _expandedBody
                      ? context.t('social_posts.see_less')
                      : context.t('social_posts.see_more'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          if (_post.algoSnippet != null &&
              _post.algoSnippet!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF14141A) : const Color(0xFFF3F4F8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _post.algoSnippet!,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _post.algoSnippet!),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tRead(
                                  'social_posts.code_copied_terminal',
                                ),
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                          context.push('/terminal');
                        }
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(
                        context.t('social_posts.test_in_terminal'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_post.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (widget.dataSaverMode && !_loadImageAnyway)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(tokens.chipRadius),
                  onTap: () => setState(() => _loadImageAnyway = true),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(tokens.chipRadius),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.data_saver_on_rounded,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          context.t('discover.load_image_eco'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              GestureDetector(
                onTap: () async {
                  final provider = await resolveCachedMediaImageProvider(
                    _post.mediaUrls.first,
                  );
                  if (!context.mounted) return;
                  FullScreenImageViewer.show(
                    context,
                    imageProvider: provider,
                  );
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 460),
                    child: AppNetworkImage(
                      url: _post.mediaUrls.first,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: tokens.cardBorder),
          const SizedBox(height: 10),
          PostActionBar(
            reactionsCount: _post.reactionsCount,
            commentsCount: _post.commentsCount,
            isUsefulActive: _post.myReaction != null,
            isSaved: _post.isSaved,
            showReshare:
                _post.audience == PostAudience.public && _post.allowReshare,
            onToggleUseful: () => _react(ReactionType.useful),
            onOpenComments: _openComments,
            onAskAi: () {
              context.push(
                '/ngenou-chat',
                extra: <String, String?>{
                  'author': _post.authorName,
                  'title': _post.title,
                  'body': _post.algoSnippet != null &&
                          _post.algoSnippet!.trim().isNotEmpty
                      ? context.tRead('social_posts.ask_ai_algo_prefix', {
                          'body': _post.body,
                          'snippet': _post.algoSnippet!,
                        })
                      : _post.body,
                },
              );
            },
            onReshare: () async {
              if (!requireOnline(context)) return;
              final prefix = _post.title != null && _post.title!.isNotEmpty
                  ? context.tRead('social_posts.reshare_prefix_title', {
                      'author': _post.authorName,
                      'title': _post.title!,
                    })
                  : context.tRead('social_posts.reshare_prefix', {
                      'author': _post.authorName,
                    });
              final created = await Navigator.push<SocialPost>(
                context,
                MaterialPageRoute(
                  builder: (_) => PostComposerPage(
                    initialType: _post.postType,
                    initialTitle: _post.title,
                    initialBody: '$prefix${_post.body}',
                    linkedCourseId: _post.linkedCourseId,
                    initialAlgoSnippet: _post.algoSnippet,
                  ),
                ),
              );
              if (created != null && context.mounted) {
                showUserSuccessSnackBar(
                  context,
                  context.tRead('social_posts.reshare_success'),
                );
              }
            },
            onToggleSave: _toggleSave,
          ),
        ],
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return context.t('social_posts.time_just_now');
    if (diff.inHours < 1) {
      return context.t('social_posts.time_minutes_ago', {
        'count': '${diff.inMinutes}',
      });
    }
    if (diff.inDays < 1) {
      return context.t('social_posts.time_hours_ago', {
        'count': '${diff.inHours}',
      });
    }
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}
