import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';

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

  Future<void> _load() async {
    // 1. Afficher le cache local instantanément
    final cached = await SocialPostsService.getCachedComments(widget.post.id);
    if (cached.isNotEmpty && mounted) {
      setState(() {
        _comments = cached;
        _loading = false;
      });
    } else {
      setState(() => _loading = true);
    }

    // 2. Rafraîchir depuis le serveur (timeout 6s)
    try {
      final list = await SocialPostsService.fetchComments(widget.post.id);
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
    final idx = _comments.indexWhere((e) => e.id == c.id);
    if (idx == -1) return;

    final prevLiked = c.isLikedByMe;
    final nextLiked = !prevLiked;
    final nextCount = (c.likesCount + (nextLiked ? 1 : -1)).clamp(0, 999999);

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

  String _formatDate(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inHours < 1) return '${diff.inMinutes} min';
    if (diff.inDays < 1) return '${diff.inHours} h';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    final roots = _comments.where((c) => c.parentId == null).toList();
    final childrenByParent = <String, List<PostComment>>{};
    for (final c in _comments) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _comments.length);
      },
      child: Container(
        decoration: BoxDecoration(
          color: ngenouBgColor(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 8),
                child: Row(
                  children: [
                    Text(
                      'Commentaires (${_comments.length})',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () =>
                          Navigator.pop(context, _comments.length),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: ngenouBorderColor(isDark)),
              if (_offlineWarning)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  color: Colors.orange.withValues(alpha: 0.14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wifi_off_rounded,
                        size: 16,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Vérifiez votre connexion internet (données en cache).',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : roots.isEmpty
                        ? const NgenouEmptyState(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Aucun commentaire',
                            subtitle:
                                'Sois le premier à réagir ou poser une question !',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: roots.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 14),
                            itemBuilder: (_, idx) => _buildThreadNode(
                              roots[idx],
                              childrenByParent: childrenByParent,
                              depth: 0,
                              isDark: isDark,
                              primary: primary,
                            ),
                          ),
              ),
              _buildComposerBar(isDark, primary),
            ],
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
                              ? 'Voir 1 réponse'
                              : 'Voir les ${children.length} réponses',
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
                      'Masquer les réponses',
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
    final bubbleColor =
        isDark ? const Color(0xFF262833) : const Color(0xFFF0F2F5);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: isReply ? 14 : 17,
          backgroundColor: primary.withValues(alpha: 0.14),
          backgroundImage:
              (c.authorAvatarUrl != null && c.authorAvatarUrl!.isNotEmpty)
                  ? NetworkImage(c.authorAvatarUrl!)
                  : null,
          child: (c.authorAvatarUrl == null || c.authorAvatarUrl!.isEmpty)
              ? Text(
                  c.authorName.characters.first.toUpperCase(),
                  style: TextStyle(
                    fontSize: isReply ? 11 : 13,
                    fontWeight: FontWeight.bold,
                    color: primary,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bulle compacte style Facebook
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(18),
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
                            _formatDate(c.createdAt),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _toggleLike(c),
                            child: Text(
                              c.isLikedByMe ? 'Aimé' : 'J\'aime',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.isLikedByMe
                                    ? const Color(0xFF1877F2)
                                    : (isDark
                                        ? Colors.white70
                                        : Colors.black54),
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
                              'Répondre',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white70 : Colors.black54,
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
                                'Modifier',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      isDark ? Colors.white70 : Colors.black54,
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

  Widget _buildComposerBar(bool isDark, Color primary) {
    final activeBannerTitle = _editingComment != null
        ? 'Modification de votre commentaire'
        : _replyTo != null
            ? 'Réponse à ${_replyTo!.authorName}'
            : null;
    final activeBannerBody = _editingComment?.body ?? _replyTo?.body;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
        color: ngenouCardColor(isDark),
        border: Border(
          top: BorderSide(color: ngenouBorderColor(isDark)),
        ),
      ),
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
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focusNode,
                  decoration: ngenouInputDecoration(
                    context,
                    hintText: _editingComment != null
                        ? 'Modifier le commentaire...'
                        : _replyTo != null
                            ? 'Répondre à ${_replyTo!.authorName}...'
                            : 'Écrire un commentaire...',
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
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
    );
  }
}
