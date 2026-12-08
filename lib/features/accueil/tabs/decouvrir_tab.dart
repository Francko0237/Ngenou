import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_post.dart';
import '../../../core/services/adaptive_feed_service.dart';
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
  bool _calmMode = false;
  _FeedFilter _filter = _FeedFilter.forYou;
  List<SocialPost> _allPosts = [];
  List<RankedPost> _rankedForYou = [];
  List<MediaArticleItem> _mediaArticles = [];
  Set<String> _followingIds = {};
  Set<String> _mutedTopics = {};
  Set<String> _hiddenPostIds = {};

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
      AdaptiveFeedService.isCalmRevisionMode(),
      AdaptiveFeedService.getMutedTopics(),
      SocialPostsService.getHiddenPostIds(),
    ]);

    final allPosts = results[0] as List<SocialPost>;
    final following = results[1] as Set<String>;
    final ranked = await AdaptiveFeedService.rankForYou(
      posts: allPosts,
      followingIds: following,
    );

    if (mounted) {
      setState(() {
        _allPosts = allPosts;
        _followingIds = following;
        _rankedForYou = ranked;
        _dataSaver = results[2] as bool;
        _mediaArticles = results[3] as List<MediaArticleItem>;
        _calmMode = results[4] as bool;
        _mutedTopics = results[5] as Set<String>;
        _hiddenPostIds = results[6] as Set<String>;
        _loading = false;
      });
    }
  }

  Future<void> _openFeedPreferencesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Préférences du fil Découvrir',
                        style: TextStyle(
                          fontSize: 17,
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
                const SizedBox(height: 8),
                const Text(
                  'Thèmes affichés dans « Pour toi »',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PostType.values.map((t) {
                    final active = !_mutedTopics.contains(t.value);
                    return FilterChip(
                      label: Text(t.label),
                      selected: active,
                      onSelected: (val) async {
                        if (val) {
                          await AdaptiveFeedService.unmuteTopic(t.value);
                          _mutedTopics.remove(t.value);
                        } else {
                          await AdaptiveFeedService.muteTopic(t.value);
                          _mutedTopics.add(t.value);
                        }
                        setSheetState(() {});
                        _loadFeed();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _hiddenPostIds.isEmpty
                            ? 'Aucune publication masquée.'
                            : '${_hiddenPostIds.length} publication(s) masquée(s)',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                    if (_hiddenPostIds.isNotEmpty)
                      TextButton.icon(
                        onPressed: () async {
                          await SocialPostsService.unhideAllPosts();
                          _hiddenPostIds.clear();
                          setSheetState(() {});
                          _loadFeed();
                        },
                        icon: const Icon(Icons.visibility_rounded, size: 18),
                        label: const Text('Tout réafficher'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleCalmMode() async {
    final next = !_calmMode;
    await AdaptiveFeedService.setCalmRevisionMode(next);
    if (mounted) {
      setState(() => _calmMode = next);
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
                    tooltip: 'Préférences du fil (thèmes & masqués)',
                    onPressed: _openFeedPreferencesSheet,
                    icon: Badge(
                      isLabelVisible:
                          _mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty,
                      child: const Icon(Icons.tune_rounded),
                    ),
                  ),
                  IconButton(
                    tooltip: _calmMode
                        ? 'Désactiver Révision calme'
                        : 'Mode Révision calme (Focus)',
                    onPressed: _toggleCalmMode,
                    icon: Icon(
                      _calmMode
                          ? Icons.self_improvement_rounded
                          : Icons.self_improvement_outlined,
                      color: _calmMode ? const Color(0xFF9B59B6) : null,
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

              // ── Mode Révision calme (Focus) ───────────────────────────────
              if (_calmMode) ...[
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E26) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF9B59B6).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.self_improvement_rounded,
                        size: 46,
                        color: Color(0xFF9B59B6),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Mode Révision calme actif',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Le fil social est mis en pause pour te laisser te concentrer sur tes cours, tes tâches et le Tuteur IA.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          if (widget.onExploreCourses != null)
                            FilledButton.icon(
                              onPressed: widget.onExploreCourses,
                              icon: const Icon(Icons.auto_stories_rounded, size: 18),
                              label: const Text('Aller à mes cours'),
                            ),
                          OutlinedButton(
                            onPressed: _toggleCalmMode,
                            child: const Text('Réafficher le fil'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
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
              else if (_filter == _FeedFilter.forYou &&
                  _rankedForYou.isEmpty &&
                  _mediaArticles.isEmpty)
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
                      const Text(
                        'Aucune publication ici pour le moment.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      if (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                        TextButton.icon(
                          onPressed: _openFeedPreferencesSheet,
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('Gérer les thèmes / posts masqués'),
                        )
                      else
                        TextButton.icon(
                          onPressed: _openComposer,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Partager la première publication'),
                        ),
                    ],
                  ),
                )
              else if (_filter != _FeedFilter.forYou && items.isEmpty)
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
                      if (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                        TextButton.icon(
                          onPressed: _openFeedPreferencesSheet,
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('Gérer les thèmes / posts masqués'),
                        )
                      else
                        TextButton.icon(
                          onPressed: _openComposer,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Partager la première publication'),
                        ),
                    ],
                  ),
                )
              else if (_filter == _FeedFilter.forYou) ...[
                ..._rankedForYou.map(
                  (rp) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SocialPostCard(
                      post: rp.post,
                      dataSaverMode: _dataSaver,
                      adaptiveReason: rp.reasonLabel,
                      onPostRemoved: _loadFeed,
                      onAuthorBlocked: (_) => _loadFeed(),
                      onLessOfTopic: _loadFeed,
                    ),
                  ),
                ),
                if (_mediaArticles.isNotEmpty)
                  ..._mediaArticles.map(
                    (art) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MediaArticleCard(article: art),
                    ),
                  ),
              ] else ...[
                ...items.map(
                  (post) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SocialPostCard(
                      post: post,
                      dataSaverMode: _dataSaver,
                      onPostRemoved: _loadFeed,
                      onAuthorBlocked: (_) => _loadFeed(),
                      onLessOfTopic: _loadFeed,
                    ),
                  ),
                ),
              ],
              ],
            ],
          ),
        );
      },
    );
  }
}
