import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/models/social_post.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../core/services/adaptive_feed_service.dart';
import '../../../core/services/media_sources_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/services/social_profile_service.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../../../core/widgets/ngenou_ui.dart';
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
  final GlobalKey? optionsKey;
  final GlobalKey? publishKey;

  const DecouvrirTab({
    super.key,
    required this.username,
    this.onExploreCourses,
    this.optionsKey,
    this.publishKey,
  });

  @override
  State<DecouvrirTab> createState() => _DecouvrirTabState();
}

class _DecouvrirTabState extends State<DecouvrirTab> {
  bool _loading = true;
  bool _dataSaver = false;
  _FeedFilter _filter = _FeedFilter.forYou;
  List<SocialPost> _allPosts = [];
  List<RankedPost> _rankedForYou = [];
  List<MediaArticleItem> _mediaArticles = [];
  Set<String> _followingIds = {};
  Set<String> _mutedTopics = {};
  Set<String> _hiddenPostIds = {};
  bool _hasUnseenPrefDot = false;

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
      AdaptiveFeedService.getMutedTopics(),
      SocialPostsService.getHiddenPostIds(),
    ]);

    final allPosts = results[0] as List<SocialPost>;
    final following = results[1] as Set<String>;
    final ranked = await AdaptiveFeedService.rankForYou(
      posts: allPosts,
      followingIds: following,
    );
    // Mémoriser les premiers posts vus pour favoriser la nouveauté au prochain rafraîchissement
    AdaptiveFeedService.markPostsSeen(
      ranked.take(8).map((r) => r.post.id),
    );

    if (mounted) {
      setState(() {
        _allPosts = allPosts;
        _followingIds = following;
        _rankedForYou = ranked;
        _dataSaver = results[2] as bool;
        _mediaArticles = results[3] as List<MediaArticleItem>;
        _mutedTopics = results[4] as Set<String>;
        _hiddenPostIds = results[5] as Set<String>;
        _loading = false;
      });
    }
  }

  Future<void> _onNewPreferenceItem() async {
    if (mounted) {
      setState(() => _hasUnseenPrefDot = true);
    }
    await _loadFeed();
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
                Builder(
                  builder: (sheetCtx) {
                    final themeProvider = sheetCtx.watch<ThemeProvider>();
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(
                        Icons.center_focus_strong_rounded,
                        color: Color(0xFF3498DB),
                      ),
                      title: const Text('Mode Focus'),
                      subtitle: const Text(
                        'Plein écran, silence des distractions et pause du fil social',
                      ),
                      value: themeProvider.isFocusMode,
                      onChanged: (v) async {
                        await themeProvider.toggleFocusMode(v);
                      },
                    );
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(
                    Icons.data_saver_on_rounded,
                    color: Color(0xFF2ECC71),
                  ),
                  title: const Text('Économie de data'),
                  subtitle: const Text('Charger les images à la demande'),
                  value: _dataSaver,
                  onChanged: (v) async {
                    await SocialPostsService.setDataSaverEnabled(v);
                    setSheetState(() => _dataSaver = v);
                    if (mounted) setState(() {});
                  },
                ),
                const Divider(),
                const SizedBox(height: 6),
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
    if (mounted && _hasUnseenPrefDot) {
      setState(() => _hasUnseenPrefDot = false);
    }
  }

  Future<void> _toggleFocusMode() async {
    final provider = context.read<ThemeProvider>();
    await provider.toggleFocusMode(!provider.isFocusMode);
  }

  Future<void> _openComposer() async {
    final created = await Navigator.push<SocialPost>(
      context,
      MaterialPageRoute(builder: (_) => const PostComposerPage()),
    );
    if (created != null && mounted && created.audience != PostAudience.group) {
      final updatedAll = [created, ..._allPosts.where((p) => p.id != created.id)];
      final ranked = await AdaptiveFeedService.rankForYou(
        posts: updatedAll,
        followingIds: _followingIds,
      );
      if (mounted) {
        setState(() {
          _allPosts = updatedAll;
          _rankedForYou = ranked;
        });
      }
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
    final isFocusMode = context.watch<ThemeProvider>().isFocusMode;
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
                    key: widget.optionsKey,
                    tooltip: 'Options & préférences du fil',
                    onPressed: _openFeedPreferencesSheet,
                    icon: Badge(
                      isLabelVisible: _hasUnseenPrefDot,
                      child: const Icon(Icons.tune_rounded),
                    ),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    key: widget.publishKey,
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

              // ── Mode Focus (sans distractions + pause du fil) ──────────────
              if (isFocusMode) ...[
                NgenouCard(
                  highlightColor: const Color(0xFF3498DB),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.center_focus_strong_rounded,
                        size: 46,
                        color: Color(0xFF3498DB),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Mode Focus actif',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Les notifications sont réduites et le fil social est en pause pour te laisser te concentrer sur tes cours, tes tâches et le Tuteur IA.',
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
                            onPressed: _toggleFocusMode,
                            child: const Text('Désactiver le mode Focus'),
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

              // ── Filtres modernes du fil ────────────────────────────────────
              NgenouPillTabs(
                labels: _FeedFilter.values.map((f) => f.label).toList(),
                selectedIndex: _filter.index,
                scrollable: true,
                onChanged: (idx) =>
                    setState(() => _filter = _FeedFilter.values[idx]),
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
                NgenouCard(
                  padding: const EdgeInsets.all(12),
                  child: NgenouEmptyState(
                    icon: Icons.explore_outlined,
                    title: 'Aucune publication pour le moment',
                    subtitle:
                        'Partage une découverte, une question ou réactive tes thèmes masqués.',
                    actionLabel:
                        (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                            ? 'Gérer mes filtres'
                            : 'Publier',
                    onAction:
                        (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                            ? _openFeedPreferencesSheet
                            : _openComposer,
                    accentColor: primary,
                  ),
                )
              else if (_filter != _FeedFilter.forYou && items.isEmpty)
                NgenouCard(
                  padding: const EdgeInsets.all(12),
                  child: NgenouEmptyState(
                    icon: Icons.explore_outlined,
                    title: _filter == _FeedFilter.following
                        ? 'Aucun post de tes abonnements'
                        : 'Aucune publication dans ce filtre',
                    subtitle: _filter == _FeedFilter.following
                        ? 'Abonne-toi à des enseignants ou créateurs pour suivre leurs nouveautés.'
                        : 'Sois le premier à lancer la discussion !',
                    actionLabel: 'Publier',
                    onAction: _openComposer,
                    accentColor: primary,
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
                      onPostRemoved: _onNewPreferenceItem,
                      onAuthorBlocked: (_) => _loadFeed(),
                      onLessOfTopic: _onNewPreferenceItem,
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
                      onPostRemoved: _onNewPreferenceItem,
                      onAuthorBlocked: (_) => _loadFeed(),
                      onLessOfTopic: _onNewPreferenceItem,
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
