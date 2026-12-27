import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_post.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/chat_sound_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/theme/ngenou_theme_ext.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'widgets/post_type_badge.dart';

class PostCommentsSheet extends StatefulWidget {
  final SocialPost post;
  const PostCommentsSheet({super.key, required this.post});

  @override
  State<PostCommentsSheet> createState() => _PostCommentsSheetState();
}

class _PostCommentsSheetState extends State<PostCommentsSheet> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  bool _loading = true;
  bool _offlineWarning = false;
  bool _sending = false;
  List<PostComment> _comments = [];
  final Set<String> _expandedIds = {};
  PostComment? _replyTo;
  PostComment? _editingComment;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // 1. Afficher le cache local instantanément
    if (!forceRefresh) {
      final cached = await SocialPostsService.getCachedComments(widget.post.id);
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _comments = cached;
          _loading = false;
        });
      } else if (mounted) {
        setState(() => _loading = true);
      }
    } else if (_comments.isEmpty && mounted) {
      setState(() => _loading = true);
    }

    // 2. Rafraîchir depuis le serveur (timeout 6s, SWR mémoire)
    try {
      final list = await SocialPostsService.fetchComments(
        widget.post.id,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _comments = list;
          _loading = false;
          _offlineWarning = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _offlineWarning = true;
        });
      }
    }
  }

  Future<void> _submit() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    if (!requireOnline(context)) return;
    setState(() => _sending = true);
    try {
      if (_editingComment != null) {
        final target = _editingComment!;
        await SocialPostsService.updateComment(
          commentId: target.id,
          body: text,
        );
        if (mounted) {
          final idx = _comments.indexWhere((e) => e.id == target.id);
          if (idx != -1) {
            _comments[idx] = _comments[idx].copyWith(body: text);
          }
          _ctrl.clear();
          setState(() {
            _editingComment = null;
            _sending = false;
          });
        }
        return;
      }

      final parentId = _replyTo?.id;
      final c = await SocialPostsService.addComment(
        postId: widget.post.id,
        body: text,
        parentId: parentId,
      );
      ChatSoundService.instance.playSent();
      if (mounted) {
        _ctrl.clear();
        setState(() {
          _comments.add(c);
          if (parentId != null) _expandedIds.add(parentId);
          _replyTo = null;
          _sending = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _toggleLike(PostComment c) async {
    if (!requireOnline(context)) return;
    final idx = _comments.indexWhere((e) => e.id == c.id);
    if (idx == -1) return;

    final prevLiked = c.isLikedByMe;
    final nextLiked = !prevLiked;
    final nextCount = (c.likesCount + (nextLiked ? 1 : -1)).clamp(0, 999999);

    if (nextLiked) {
      ChatSoundService.instance.playUseful();
    }

    setState(() {
      _comments[idx] = c.copyWith(
        isLikedByMe: nextLiked,
        likesCount: nextCount,
      );
    });

    try {
      await SocialPostsService.toggleCommentLike(
        commentId: c.id,
        currentlyLiked: prevLiked,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _comments[idx] = c);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  String _formatDate(BuildContext context, DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return context.t('social_posts.time_just_now');
    if (diff.inHours < 1) {
      return context.t('social_posts.time_minutes_short', {
        'count': '${diff.inMinutes}',
      });
    }
    if (diff.inDays < 1) {
      return context.t('social_posts.time_hours_short', {
        'count': '${diff.inHours}',
      });
    }
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.ngenouTokens;
    final isDesktop = context.isDesktop;

    final roots = _comments.where((c) => c.parentId == null).toList();
    final childrenByParent = <String, List<PostComment>>{};
    for (final c in _comments) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    final commentsBody = Column(
      children: [
        if (_offlineWarning)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            color: tokens.subtleSurface,
            child: Row(
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  size: 16,
                  color: tokens.mutedText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('social_posts.comments_offline_cached'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () => _load(forceRefresh: true),
                  child: Text(context.t('common.retry')),
                ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : roots.isEmpty
                  ? AppEmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: context.t('social_posts.comments_empty_title'),
                      subtitle: context.t('social_posts.comments_empty_sub'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: roots.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (_, idx) => _buildThreadNode(
                        roots[idx],
                        childrenByParent: childrenByParent,
                        depth: 0,
                        isDark: isDark,
                        primary: primary,
                      ),
                    ),
        ),
        _buildComposerBar(isDark, primary, showUserAvatar: isDesktop),
      ],
    );

    if (isDesktop) {
      return PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.pop(context, _comments.length);
        },
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.pop(context, _comments.length),
          },
          child: _buildDesktopSplitModal(
            context,
            isDark: isDark,
            commentsBody: commentsBody,
          ),
        ),
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _comments.length);
      },
      child: AppBottomSheet(
        title: context.t('social_posts.comments_title_count', {
          'count': '${_comments.length}',
        }),
        heightFactor: 0.80,
        onClose: () => Navigator.pop(context, _comments.length),
        child: commentsBody,
      ),
    );
  }

  Widget _buildDesktopSplitModal(
    BuildContext context, {
    required bool isDark,
    required Widget commentsBody,
  }) {
    final c = context.colors;
    final post = widget.post;
    final maxH = math.min(680.0, MediaQuery.of(context).size.height * 0.84);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 960,
          maxHeight: maxH,
          minHeight: 420,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: c.cardSurface,
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            border: Border.all(color: c.border),
            boxShadow: AppShadows.desktopDialog(isDark: isDark),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Panneau gauche : contexte de la publication ───────────────
                Expanded(
                  flex: 5,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.subtleSurface.withValues(
                        alpha: isDark ? 0.55 : 0.65,
                      ),
                      border: Border(right: BorderSide(color: c.border)),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              UserAvatar(
                                name: post.authorName,
                                avatarUrl: post.authorAvatarUrl,
                                radius: 19,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            post.authorName,
                                            style: context.text.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (post.authorVerified) ...[
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.verified_rounded,
                                            size: 14,
                                            color: Color(0xFF3498DB),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      _formatDate(context, post.createdAt),
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              PostTypeBadge(postType: post.postType),
                            ],
                          ),
                          if (post.title != null &&
                              post.title!.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              post.title!.trim(),
                              style: context.text.titleLarge?.copyWith(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          SelectableText(
                            post.body,
                            style: context.text.bodyMedium?.copyWith(
                              color: c.textPrimary,
                              height: 1.55,
                            ),
                          ),
                          if (post.algoSnippet != null &&
                              post.algoSnippet!.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: c.background,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.chip),
                                border: Border.all(color: c.border),
                              ),
                              child: SelectableText(
                                post.algoSnippet!.trim(),
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                          ],
                          if (post.mediaUrls.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.chip),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxHeight: 280),
                                child: AppNetworkImage(
                                  url: post.mediaUrls.first,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Divider(height: 1, color: c.border),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  border: Border.all(color: c.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lightbulb_outline_rounded,
                                      size: 14,
                                      color: c.primary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${context.t('discover.useful')} (${post.reactionsCount})',
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  border: Border.all(color: c.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 14,
                                      color: c.textSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${_comments.length}',
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── Panneau droit : fil de commentaires + saisie ──────────────
                Expanded(
                  flex: 6,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: c.primaryContainer,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Icon(
                                Icons.forum_outlined,
                                size: 18,
                                color: c.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                context.t('social_posts.comments_title_count', {
                                  'count': '${_comments.length}',
                                }),
                                style: context.text.titleLarge?.copyWith(
                                  fontSize: 16.5,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: context.t('common.refresh'),
                              constraints: const BoxConstraints(
                                minWidth: 38,
                                minHeight: 38,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.refresh_rounded,
                                size: 19,
                                color: c.textSecondary,
                              ),
                              onPressed: () => _load(forceRefresh: true),
                            ),
                            const SizedBox(width: 2),
                            IconButton(
                              tooltip: context.t('common.close'),
                              constraints: const BoxConstraints(
                                minWidth: 38,
                                minHeight: 38,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: c.textSecondary,
                              ),
                              onPressed: () =>
                                  Navigator.pop(context, _comments.length),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: c.border),
                      Expanded(child: commentsBody),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThreadNode(
    PostComment c, {
    required Map<String, List<PostComment>> childrenByParent,
    required int depth,
    required bool isDark,
    required Color primary,
  }) {
    final children = childrenByParent[c.id] ?? const <PostComment>[];
    final isExpanded = _expandedIds.contains(c.id);
    final indent = depth == 0 ? 0.0 : (depth <= 2 ? 32.0 : 18.0);

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFacebookCommentRow(
            c,
            isReply: depth > 0,
            isDark: isDark,
            primary: primary,
          ),
          if (children.isNotEmpty) ...[
            if (!isExpanded)
              Padding(
                padding: const EdgeInsets.only(left: 42, top: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _expandedIds.add(c.id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.subdirectory_arrow_right_rounded,
                          size: 16,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          children.length == 1
                              ? context.t('social_posts.comments_view_one_reply')
                              : context.t(
                                  'social_posts.comments_view_replies',
                                  {'count': '${children.length}'},
                                ),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              for (int i = 0; i < children.length; i++) ...[
                _buildThreadNode(
                  children[i],
                  childrenByParent: childrenByParent,
                  depth: depth + 1,
                  isDark: isDark,
                  primary: primary,
                ),
                if (i < children.length - 1) const SizedBox(height: 8),
              ],
              Padding(
                padding: const EdgeInsets.only(left: 42, top: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _expandedIds.remove(c.id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      context.t('social_posts.comments_hide_replies'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildFacebookCommentRow(
    PostComment c, {
    required bool isReply,
    required bool isDark,
    required Color primary,
  }) {
    final myUid = AuthService.currentUser?.id;
    final isMine = myUid != null && myUid == c.authorId;
    final tokens = context.ngenouTokens;
    final bubbleColor = tokens.subtleSurface;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UserAvatar(
          name: c.authorName,
          avatarUrl: c.authorAvatarUrl,
          radius: isReply ? 14 : 17,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            c.authorName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (c.authorVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 13,
                            color: Color(0xFF3498DB),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.body,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.93)
                            : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              // Ligne d'actions style Facebook : Temps • J'aime • Répondre • Modifier ... 1 👍
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 14,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _formatDate(context, c.createdAt),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _toggleLike(c),
                            child: Text(
                              c.isLikedByMe
                                  ? context.t('social_posts.comments_liked')
                                  : context.t('social_posts.comments_like'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.isLikedByMe
                                    ? primary
                                    : tokens.mutedText,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _editingComment = null;
                                _replyTo = c;
                              });
                              _focusNode.requestFocus();
                            },
                            child: Text(
                              context.t('social_posts.comments_reply'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: tokens.mutedText,
                              ),
                            ),
                          ),
                          if (isMine)
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _replyTo = null;
                                  _editingComment = c;
                                  _ctrl.text = c.body;
                                });
                                _focusNode.requestFocus();
                              },
                              child: Text(
                                context.t('common.edit'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.mutedText,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (c.likesCount > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${c.likesCount}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.all(3.5),
                            decoration: const BoxDecoration(
                              color: Color(0xFF1877F2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.thumb_up_rounded,
                              size: 10,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildComposerBar(
    bool isDark,
    Color primary, {
    bool showUserAvatar = false,
  }) {
    final tokens = context.ngenouTokens;
    final currentName =
        (AuthService.currentUser?.userMetadata?['username'] as String?) ?? 'N';
    final activeBannerTitle = _editingComment != null
        ? context.t('social_posts.comments_editing_banner')
        : _replyTo != null
            ? context.t('social_posts.comments_replying_banner', {
                'name': _replyTo!.authorName,
              })
            : null;
    final activeBannerBody = _editingComment?.body ?? _replyTo?.body;

    return Container(
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        border: Border(
          top: BorderSide(color: tokens.cardBorder),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (activeBannerTitle != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border(left: BorderSide(color: primary, width: 3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeBannerTitle,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                        if (activeBannerBody != null)
                          Text(
                            activeBannerBody,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () => setState(() {
                      _replyTo = null;
                      _editingComment = null;
                      _ctrl.clear();
                    }),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              if (showUserAvatar) ...[
                UserAvatar(
                  name: currentName,
                  avatarUrl: AuthService.cachedAvatarUrl,
                  radius: 16,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focusNode,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: tokens.subtleSurface,
                    hintText: _editingComment != null
                        ? context.t('social_posts.comments_edit_hint')
                        : _replyTo != null
                            ? context.t('social_posts.comments_reply_hint', {
                                'name': _replyTo!.authorName,
                              })
                            : context.t('social_posts.comments_write_hint'),
                    hintStyle: TextStyle(color: tokens.mutedText),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: primary, width: 1.5),
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _editingComment != null
                            ? Icons.check_rounded
                            : Icons.send_rounded,
                        size: 19,
                      ),
              ),
            ],
          ),
        ],
      ),
    ),
    ),
    );
  }
}
