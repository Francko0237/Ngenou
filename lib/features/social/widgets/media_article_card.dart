import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/media_sources_service.dart';

class MediaArticleCard extends StatelessWidget {
  final MediaArticleItem article;
  const MediaArticleCard({super.key, required this.article});

  Future<void> _openCommentsSheet(BuildContext context) async {
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return FutureBuilder<List<MediaArticleComment>>(
              future: MediaSourcesService.fetchComments(article.id),
              builder: (ctx, snap) {
                final comments = snap.data ?? const <MediaArticleComment>[];
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom,
                  ),
                  child: SizedBox(
                    height: MediaQuery.of(ctx).size.height * 0.65,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Discussions de la communauté',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            'Source externe en lecture seule — seuls les membres NGENOU participent à la discussion.',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey),
                          ),
                        ),
                        const Divider(),
                        Expanded(
                          child: snap.connectionState == ConnectionState.waiting
                              ? const Center(child: CircularProgressIndicator())
                              : comments.isEmpty
                                  ? const Center(
                                      child: Text('Lance la discussion !'),
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.all(14),
                                      itemCount: comments.length,
                                      itemBuilder: (_, i) {
                                        final c = comments[i];
                                        return ListTile(
                                          dense: true,
                                          title: Text(
                                            c.authorName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          subtitle: Text(c.body),
                                        );
                                      },
                                    ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: ctrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Partager ton avis...',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: () async {
                                  if (ctrl.text.trim().isEmpty) return;
                                  await MediaSourcesService.addComment(
                                    articleId: article.id,
                                    body: ctrl.text,
                                  );
                                  ctrl.clear();
                                  setSheetState(() {});
                                },
                                icon: const Icon(Icons.send_rounded),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E26) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF0D9488).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: const Color(0xFF0D9488).withValues(alpha: 0.16),
                child: const Icon(
                  Icons.newspaper_rounded,
                  size: 16,
                  color: Color(0xFF0D9488),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  article.sourceName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Média • ${article.domainTag}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0D9488),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            article.title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          if (article.excerpt.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              article.excerpt,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(article.externalUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Lire la source'),
              ),
              TextButton.icon(
                onPressed: () => _openCommentsSheet(context),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text('Discuter'),
              ),
              IconButton(
                tooltip: 'Expliquer avec Ngenou IA',
                onPressed: () => context.push(
                  '/ngenou-chat',
                  extra: <String, String?>{
                    'author': article.sourceName,
                    'title': article.title,
                    'body': article.excerpt,
                  },
                ),
                icon: Icon(Icons.psychology_outlined, color: primary, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
