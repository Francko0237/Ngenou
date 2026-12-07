import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/services/social_posts_service.dart';

class PostCommentsSheet extends StatefulWidget {
  final SocialPost post;
  const PostCommentsSheet({super.key, required this.post});

  @override
  State<PostCommentsSheet> createState() => _PostCommentsSheetState();
}

class _PostCommentsSheetState extends State<PostCommentsSheet> {
  final _ctrl = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  List<PostComment> _comments = [];
  PostComment? _replyTo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await SocialPostsService.fetchComments(widget.post.id);
      if (mounted) {
        setState(() {
          _comments = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final c = await SocialPostsService.addComment(
        postId: widget.post.id,
        body: text,
        parentId: _replyTo?.id,
      );
      if (mounted) {
        _ctrl.clear();
        setState(() {
          _comments.add(c);
          _replyTo = null;
          _sending = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roots = _comments.where((c) => c.parentId == null).toList();
    final repliesByParent = <String, List<PostComment>>{};
    for (final c in _comments) {
      if (c.parentId != null) {
        repliesByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _comments.length);
      },
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Text(
                      'Commentaires (${_comments.length})',
                      style: const TextStyle(
                        fontSize: 16,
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
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : roots.isEmpty
                        ? const Center(
                            child: Text('Aucun commentaire pour le moment.'),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: roots.length,
                            itemBuilder: (_, idx) {
                              final c = roots[idx];
                              final replies = repliesByParent[c.id] ?? const [];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _commentTile(c, canReply: true),
                                  for (final r in replies)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 28),
                                      child: _commentTile(r, canReply: false),
                                    ),
                                  const SizedBox(height: 8),
                                ],
                              );
                            },
                          ),
              ),
              if (_replyTo != null)
                Container(
                  color: Theme.of(context)
                      .primaryColor
                      .withValues(alpha: 0.08),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Réponse à ${_replyTo!.authorName}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _replyTo = null),
                        child: const Icon(Icons.close_rounded, size: 16),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        decoration: const InputDecoration(
                          hintText: 'Écrire un commentaire...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _commentTile(PostComment c, {required bool canReply}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            child: Text(
              c.authorName.characters.first.toUpperCase(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.authorName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(c.body, style: const TextStyle(fontSize: 13.5)),
                if (canReply)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 24),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() => _replyTo = c),
                    child: const Text(
                      'Répondre',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
