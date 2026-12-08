import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_post.dart';
import '../../../core/services/media_sources_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/services/social_profile_service.dart';
import '../../social/friends_page.dart';
import '../../social/groups_page.dart';
import '../../social/personal_space_page.dart';
import '../../social/post_composer_page.dart';
import '../../social/widgets/media_article_card.dart';
import '../../social/widgets/social_post_card.dart';
import '../widgets/first_steps_checklist_card.dart';

enum _FeedFilter {
  forYou('Pour toi'),
  following('Abonnements'),
  questions('Questions & Entraide'),
  creations('Créations');

  final String label;
  const _FeedFilter(this.label);
}

class DecouvrirTab extends StatefulWidget {
  final String username;
  final VoidCallback? onExploreCourses;

  const DecouvrirTab({
    super.key,
    required this.username,
    this.onExploreCourses,
  });

  @override
  State<DecouvrirTab> createState() => _DecouvrirTabState();
}

class _DecouvrirTabState extends State<DecouvrirTab> {
  bool _loading = true;
  bool _dataSaver = false;
  _FeedFilter _filter = _FeedFilter.forYou;
  List<SocialPost> _allPosts = [];
  List<MediaArticleItem> _mediaArticles = [];
  Set<String> _followingIds = {};

  @override
  void initState() {
    super.initState();
    _loadFeed();
  }

  Future<void> _loadFeed() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      SocialPostsService.fetchPublicFeed(),
      SocialProfileService.getMyFollowingIds(),
      SocialPostsService.isDataSaverEnabled(),
      MediaSourcesService.fetchActiveArticles(),
    ]);

    if (mounted) {
      setState(() {
        _allPosts = results[0] as List<SocialPost>;
        _followingIds = results[1] as Set<String>;
        _dataSaver = results[2] as bool;
        _mediaArticles = results[3] as List<MediaArticleItem>;
        _loading = false;
      });
    }
  }

  Future<void> _toggleDataSaver() async {
    final next = !_dataSaver;
    await SocialPostsService.setDataSaverEnabled(next);
    if (mounted) {
      setState(() => _dataSaver = next);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            next
                ? 'Mode Économie de data activé (images chargées à la demande).'
                : 'Mode Économie de data désactivé.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openComposer() async {
    final created = await Navigator.push<SocialPost>(
      context,
      MaterialPageRoute(builder: (_) => const PostComposerPage()),
    );
    if (created != null && mounted && created.audience == PostAudience.public) {
      setState(() => _allPosts.insert(0, created));
    }
  }

  List<SocialPost> get _filteredPosts {
    return switch (_filter) {
      _FeedFilter.forYou => _allPosts,
      _FeedFilter.following =>
        _allPosts.where((p) => _followingIds.contains(p.authorId)).toList(),
      _FeedFilter.questions => _allPosts
          .where(
            (p) =>
                p.postType == PostType.question ||
                p.postType == PostType.discussion,
          )
          .toList(),
      _FeedFilter.creations => _allPosts
          .where((p) => p.postType == PostType.projectShowcase)
          .toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final items = _filteredPosts;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final hPad = w > 1200 ? w * 0.14 : w > 760 ? w * 0.08 : 16.0;

        return RefreshIndicator(
          onRefresh: _loadFeed,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 96),
            children: [
              // ── En-tête sobre & actions rapides ────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bonjour, ${widget.username}',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF15151C),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Découvertes, questions et partages de la communauté',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _dataSaver
                        ? 'Économie de data : Activée'
                        : 'Activer l\'économie de data',
                    onPressed: _toggleDataSaver,
                    icon: Icon(
                      _dataSaver
                          ? Icons.data_saver_on_rounded
                          : Icons.data_saver_off_rounded,
                      color: _dataSaver ? const Color(0xFF2ECC71) : null,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Groupes & Communautés',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const GroupsPage()),
                    ),
                    icon: const Icon(Icons.groups_outlined),
                  ),
                  IconButton(
                    tooltip: 'Amis & Camarades',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FriendsPage()),
                    ),
                    icon: const Icon(Icons.people_outline_rounded),
                  ),
                  IconButton(
                    tooltip: 'Mon Jardin & Enregistrés',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PersonalSpacePage(),
                      ),
                    ),
                    icon: const Icon(Icons.bookmarks_outlined),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    onPressed: _openComposer,
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: const Text('Publier'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Carte douce de démarrage / reprise ─────────────────────────
              FirstStepsChecklistCard(
                onExploreCourses: widget.onExploreCourses,
              ),
              const SizedBox(height: 10),

              // ── Filtres du fil ─────────────────────────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _FeedFilter.values.map((f) {
                    final selected = _filter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.label),
                        selected: selected,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // ── Liste du fil vivant ────────────────────────────────────────
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (items.isEmpty &&
                  (_filter != _FeedFilter.forYou || _mediaArticles.isEmpty))
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E26) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.explore_outlined,
                        size: 38,
                        color: primary.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _filter == _FeedFilter.following
                            ? 'Aucune publication de tes abonnements pour l\'instant.'
                            : 'Aucune publication ici pour le moment.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _openComposer,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Partager la première publication'),
                      ),
                    ],
                  ),
                )
              else ...[
                ...items.map(
                  (post) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SocialPostCard(
                      post: post,
                      dataSaverMode: _dataSaver,
                      onPostRemoved: _loadFeed,
                      onAuthorBlocked: (_) => _loadFeed(),
                    ),
                  ),
                ),
                if (_filter == _FeedFilter.forYou && _mediaArticles.isNotEmpty)
                  ..._mediaArticles.map(
                    (art) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MediaArticleCard(article: art),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
