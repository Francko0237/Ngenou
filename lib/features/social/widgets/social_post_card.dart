import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_post.dart';
import '../../../core/services/adaptive_feed_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../post_comments_sheet.dart';
import '../post_composer_page.dart';
import '../public_profile_page.dart';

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
    final prev = _post.myReaction;
    final removing = prev == target;
    final delta = removing ? -1 : (prev == null ? 1 : 0);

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
    final newCount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PostCommentsSheet(post: _post),
    );
    if (newCount != null && mounted) {
      setState(() => _post = _post.copyWith(commentsCount: newCount));
      widget.onPostUpdated?.call(_post);
    }
  }

  Future<void> _reportPost() async {
    String selectedReason = 'Contenu inapproprié';
    final detailsCtrl = TextEditingController();
    const reasons = [
      'Contenu inapproprié',
      'Information fausse / trompeuse',
      'Harcèlement ou propos toxiques',
      'Spam / Publicité',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Signaler cette publication'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                items: reasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedReason = v);
                },
                decoration: const InputDecoration(labelText: 'Motif'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Précisions (optionnel)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Signaler'),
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
          'Signalement envoyé. Merci pour ta vigilance.',
        );
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _blockAuthor() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Bloquer ${_post.authorName} ?'),
        content: const Text(
          'Vous ne verrez plus ses publications ni ses commentaires.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bloquer'),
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
        title: const Text('Pourquoi je vois cette publication ?'),
        content: Text(
          widget.adaptiveReason ??
              'Publication récente partagée dans NGENOU.',
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await AdaptiveFeedService.muteTopic(_post.postType.value);
              if (ctx.mounted) Navigator.pop(ctx);
              widget.onLessOfTopic?.call();
            },
            child: Text('Moins de « ${_post.postType.label} »'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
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
          label: 'Annuler',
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
        message: 'Publication masquée.',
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
        title: const Text('Supprimer définitivement ?'),
        content: const Text(
          'Cette publication sera supprimée pour tout le monde.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await SocialPostsService.deletePost(_post.id);
    widget.onPostRemoved?.call();
  }

  Color _typeColor(PostType t) {
    return switch (t) {
      PostType.discovery => const Color(0xFF3498DB),
      PostType.question => const Color(0xFFE67E22),
      PostType.projectShowcase => const Color(0xFF2ECC71),
      PostType.discussion => const Color(0xFF9B59B6),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final badgeColor = _typeColor(_post.postType);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E26) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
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
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: primary.withValues(alpha: 0.16),
                      backgroundImage: (_post.authorAvatarUrl != null &&
                              _post.authorAvatarUrl!.isNotEmpty)
                          ? NetworkImage(_post.authorAvatarUrl!)
                          : null,
                      child: (_post.authorAvatarUrl == null ||
                              _post.authorAvatarUrl!.isEmpty)
                          ? Text(
                              _post.authorName.characters.first.toUpperCase(),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: primary,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              _post.authorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            if (_post.authorVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 14,
                                color: Color(0xFF3498DB),
                              ),
                            ],
                          ],
                        ),
                        Row(
                          children: [
                            Text(
                              _formatDate(_post.createdAt),
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                            if (_post.audience == PostAudience.private) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 12,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                'Privé',
                                style: TextStyle(
                                  fontSize: 11,
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                ),
                              ),
                            ] else if (_post.audience ==
                                PostAudience.friends) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.group_outlined,
                                size: 12,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                'Amis',
                                style: TextStyle(
                                  fontSize: 11,
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _post.postType.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 18),
                onSelected: (v) {
                  if (v == 'why') _showWhyThisPost();
                  if (v == 'less') {
                    final messenger = ScaffoldMessenger.of(context);
                    AdaptiveFeedService.muteTopic(_post.postType.value).then((_) {
                      widget.onLessOfTopic?.call();
                      if (mounted) {
                        _showUndoSnackBar(
                          messenger: messenger,
                          message: 'Thème « ${_post.postType.label} » masqué.',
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
                itemBuilder: (_) => [
                  if (widget.adaptiveReason != null)
                    const PopupMenuItem(
                      value: 'why',
                      child: Text('Pourquoi je vois ça ?'),
                    ),
                  PopupMenuItem(
                    value: 'less',
                    child: Text('Moins de « ${_post.postType.label} »'),
                  ),
                  const PopupMenuItem(
                    value: 'hide',
                    child: Text('Masquer'),
                  ),
                  if (_isMine)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Supprimer définitivement'),
                    ),
                  if (!_isMine) ...[
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Signaler'),
                    ),
                    const PopupMenuItem(
                      value: 'block',
                      child: Text('Bloquer cet utilisateur'),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (_post.title != null && _post.title!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _post.title!,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _post.body,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.92)
                  : Colors.black87,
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
                            const SnackBar(
                              content: Text(
                                'Code copié ! Ouverture du Terminal...',
                              ),
                              duration: Duration(seconds: 2),
                            ),
                          );
                          context.push('/terminal');
                        }
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: const Text('Tester dans le Terminal'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_post.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (widget.dataSaverMode && !_loadImageAnyway)
              OutlinedButton.icon(
                onPressed: () => setState(() => _loadImageAnyway = true),
                icon: const Icon(Icons.data_saver_on_rounded, size: 18),
                label: const Text('Charger l\'image (mode éco)'),
              )
            else
              GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  barrierColor: Colors.black87,
                  builder: (ctx) => Dialog.fullscreen(
                    backgroundColor: Colors.black,
                    child: Stack(
                      children: [
                        Center(
                          child: InteractiveViewer(
                            minScale: 0.8,
                            maxScale: 4.0,
                            child: Image.network(
                              _post.mediaUrls.first,
                              fit: BoxFit.contain,
                            ),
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
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 460),
                    child: Image.network(
                      _post.mediaUrls.first,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _actionBtn(
                icon: _post.myReaction == ReactionType.useful
                    ? Icons.lightbulb_rounded
                    : Icons.lightbulb_outline_rounded,
                label: 'Utile (${_post.reactionsCount})',
                active: _post.myReaction != null,
                activeColor: primary,
                isDark: isDark,
                onTap: () => _react(ReactionType.useful),
              ),
              const SizedBox(width: 8),
              _actionBtn(
                icon: Icons.chat_bubble_outline_rounded,
                label: '${_post.commentsCount}',
                active: false,
                activeColor: primary,
                isDark: isDark,
                onTap: _openComments,
              ),
              const SizedBox(width: 8),
              _actionBtn(
                icon: Icons.psychology_outlined,
                label: 'IA',
                active: false,
                activeColor: const Color(0xFF8B5CF6),
                isDark: isDark,
                onTap: () {
                  context.push(
                    '/ngenou-chat',
                    extra: <String, String?>{
                      'author': _post.authorName,
                      'title': _post.title,
                      'body': _post.algoSnippet != null &&
                              _post.algoSnippet!.trim().isNotEmpty
                          ? '${_post.body}\n\nCode algo :\n${_post.algoSnippet!}'
                          : _post.body,
                    },
                  );
                },
              ),
              if (_post.audience == PostAudience.public && _post.allowReshare) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Modifier et repartager',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    final prefix = _post.title != null && _post.title!.isNotEmpty
                        ? 'Partagé depuis ${_post.authorName} — ${_post.title}\n\n'
                        : 'Partagé depuis ${_post.authorName} :\n\n';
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
                      showUserSuccessSnackBar(context, 'Publication repartagée !');
                    }
                  },
                  icon: Icon(
                    Icons.repeat_rounded,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: _post.isSaved
                    ? 'Retirer des enregistrés'
                    : 'Enregistrer hors-ligne',
                visualDensity: VisualDensity.compact,
                onPressed: _toggleSave,
                icon: Icon(
                  _post.isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_outline_rounded,
                  size: 20,
                  color: _post.isSaved
                      ? primary
                      : (isDark ? Colors.white60 : Colors.black54),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required bool active,
    required Color activeColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final bg = active
        ? activeColor.withValues(alpha: 0.13)
        : (isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.04));
    final fg = active
        ? activeColor
        : (isDark ? Colors.white70 : Colors.black87);

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Il y a ${diff.inHours} h';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}
