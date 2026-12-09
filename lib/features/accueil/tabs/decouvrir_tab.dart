import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/models/social_post.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../core/services/adaptive_feed_service.dart';
import '../../../core/services/media_sources_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/services/social_profile_service.dart';
import '../../../core/theme/ngenou_theme_ext.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_tab_bar.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../../../core/widgets/ngenou_ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../social/post_composer_page.dart';
import '../../social/widgets/media_article_card.dart';
import '../../social/widgets/post_card.dart';
import '../../social/widgets/post_feed_skeleton.dart';
import '../../social/widgets/social_post_card.dart';
import '../widgets/decouvrir_right_panel.dart';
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
  final VoidCallback? onOpenQuotidien;
  final ValueListenable<int>? composerSignal;
  final GlobalKey? optionsKey;
  final GlobalKey? publishKey;

  const DecouvrirTab({
    super.key,
    required this.username,
    this.onExploreCourses,
    this.onOpenQuotidien,
    this.composerSignal,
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
    widget.composerSignal?.addListener(_onComposerSignal);
    _loadFeed();
  }

  @override
  void dispose() {
    widget.composerSignal?.removeListener(_onComposerSignal);
    super.dispose();
  }

  void _onComposerSignal() {
    if (mounted) _openComposer();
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
    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final scheme = Theme.of(ctx).colorScheme;
          final tokens = ctx.ngenouTokens;

          return AppBottomSheet(
            title: 'Préférences du fil Découvrir',
            onClose: () => Navigator.pop(ctx),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Builder(
                    builder: (sheetCtx) {
                      final themeProvider = sheetCtx.watch<ThemeProvider>();
                      return _PreferenceToggleRow(
                        icon: Icons.center_focus_strong_rounded,
                        title: 'Mode Focus',
                        subtitle:
                            'Plein écran, silence des distractions et pause du fil social',
                        value: themeProvider.isFocusMode,
                        onChanged: (v) => themeProvider.toggleFocusMode(v),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _PreferenceToggleRow(
                    icon: Icons.data_saver_on_rounded,
                    title: 'Économie de data',
                    subtitle: 'Charger les images à la demande',
                    value: _dataSaver,
                    onChanged: (v) async {
                      await SocialPostsService.setDataSaverEnabled(v);
                      setSheetState(() => _dataSaver = v);
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 18),
                  Divider(height: 1, color: tokens.cardBorder),
                  const SizedBox(height: 16),
                  const Text(
                    'Thèmes affichés dans « Pour toi »',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PostType.values.map((t) {
                      final active = !_mutedTopics.contains(t.value);
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            tokens.chipRadius,
                          ),
                          onTap: () async {
                            if (active) {
                              await AdaptiveFeedService.muteTopic(t.value);
                              _mutedTopics.add(t.value);
                            } else {
                              await AdaptiveFeedService.unmuteTopic(t.value);
                              _mutedTopics.remove(t.value);
                            }
                            setSheetState(() {});
                            _loadFeed();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? scheme.primary.withValues(
                                      alpha: isDark ? 0.22 : 0.13,
                                    )
                                  : tokens.subtleSurface,
                              borderRadius: BorderRadius.circular(
                                tokens.chipRadius,
                              ),
                              border: Border.all(
                                color: active
                                    ? scheme.primary
                                    : tokens.cardBorder,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (active) ...[
                                  Icon(
                                    Icons.check_rounded,
                                    size: 15,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  t.label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: active
                                        ? scheme.primary
                                        : tokens.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _hiddenPostIds.isEmpty
                              ? 'Aucune publication masquée.'
                              : '${_hiddenPostIds.length} publication(s) masquée(s)',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tokens.mutedText,
                          ),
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
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final primary = scheme.primary;
    final isFocusMode = context.watch<ThemeProvider>().isFocusMode;
    final items = _filteredPosts;
    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 1024;
    final showRightPanel = screenW >= 1280;

    List<Widget> buildFeedBody({required bool includeComposerCard}) {
      if (isFocusMode) {
        return [
          NgenouCard(
            highlightColor: primary,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(
                  Icons.center_focus_strong_rounded,
                  size: 46,
                  color: primary,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Mode Focus actif',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Les notifications sont réduites et le fil social est en pause pour te laisser te concentrer sur tes cours, tes tâches et le Tuteur IA.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.mutedText),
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
        ];
      }

      return [
        if (includeComposerCard) ...[
          PostCard(
            onTap: _openComposer,
            child: Row(
              children: [
                UserAvatar(name: widget.username, radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.subtleSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: tokens.cardBorder),
                    ),
                    child: Text(
                      'Partager une découverte ou poser une question...',
                      style: TextStyle(fontSize: 13.5, color: tokens.mutedText),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.edit_rounded, size: 18, color: primary),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        FirstStepsChecklistCard(onExploreCourses: widget.onExploreCourses),
        const SizedBox(height: 12),
        if (!isDesktop) ...[
          AppTabBar(
            labels: _FeedFilter.values.map((f) => f.label).toList(),
            selectedIndex: _filter.index,
            scrollable: true,
            onChanged: (idx) => setState(() => _filter = _FeedFilter.values[idx]),
          ),
          const SizedBox(height: 16),
        ],
        if (_loading)
          const PostFeedSkeleton(count: 3)
        else if (_filter == _FeedFilter.forYou &&
            _rankedForYou.isEmpty &&
            _mediaArticles.isEmpty)
          NgenouCard(
            padding: const EdgeInsets.all(16),
            child: NgenouEmptyState(
              icon: Icons.explore_outlined,
              title: 'Aucune publication pour le moment',
              subtitle:
                  'Partage une découverte, une question ou réactive tes thèmes masqués.',
              actionLabel:
                  (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                  ? 'Gérer mes filtres'
                  : 'Publier',
              onAction: (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                  ? _openFeedPreferencesSheet
                  : _openComposer,
              accentColor: primary,
            ),
          )
        else if (_filter != _FeedFilter.forYou && items.isEmpty)
          NgenouCard(
            padding: const EdgeInsets.all(16),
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
          ...List.generate(_rankedForYou.length, (idx) {
            final rp = _rankedForYou[idx];
            return _AnimatedFeedItem(
              index: idx,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SocialPostCard(
                  post: rp.post,
                  dataSaverMode: _dataSaver,
                  adaptiveReason: rp.reasonLabel,
                  onPostRemoved: _onNewPreferenceItem,
                  onAuthorBlocked: (_) => _loadFeed(),
                  onLessOfTopic: _onNewPreferenceItem,
                ),
              ),
            );
          }),
          if (_mediaArticles.isNotEmpty)
            ..._mediaArticles.map(
              (art) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: MediaArticleCard(article: art),
              ),
            ),
        ] else ...[
          ...List.generate(items.length, (idx) {
            final post = items[idx];
            return _AnimatedFeedItem(
              index: idx,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SocialPostCard(
                  post: post,
                  dataSaverMode: _dataSaver,
                  onPostRemoved: _onNewPreferenceItem,
                  onAuthorBlocked: (_) => _loadFeed(),
                  onLessOfTopic: _onNewPreferenceItem,
                ),
              ),
            );
          }),
        ],
      ];
    }

    // ── VERSION MOBILE (< 1024 px) — STRICTEMENT IDENTIQUE ─────────────────
    if (!isDesktop) {
      return RefreshIndicator(
        color: primary,
        onRefresh: _loadFeed,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final hPad = constraints.maxWidth > 760 ? 24.0 : 16.0;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 116),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bonjour, ${widget.username}',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF101B3A),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Découvertes, questions et partages de la communauté',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: tokens.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: widget.optionsKey,
                          tooltip: 'Options & préférences du fil',
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: _openFeedPreferencesSheet,
                          icon: Badge(
                            isLabelVisible: _hasUnseenPrefDot,
                            backgroundColor: primary,
                            child: Icon(
                              Icons.tune_rounded,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF101B3A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.icon(
                          key: widget.publishKey,
                          onPressed: _openComposer,
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text(
                            'Publier',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: scheme.onPrimary,
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...buildFeedBody(includeComposerCard: false),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    // ── VERSION DESKTOP (>= 1024 px) ───────────────────────────────────────
    return Container(
      decoration: isDark
          ? BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.15, -0.6),
                radius: 1.2,
                colors: [
                  primary.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Colonne centrale : Bandeau collant + Fil
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  children: [
                    // Bandeau collant (sticky)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).scaffoldBackgroundColor.withValues(alpha: 0.92),
                        border: Border(
                          bottom: BorderSide(color: tokens.cardBorder),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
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
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF101B3A),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'Découvertes, questions et partages de la communauté',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: tokens.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: widget.optionsKey,
                                tooltip: 'Options & préférences du fil',
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                onPressed: _openFeedPreferencesSheet,
                                icon: Badge(
                                  isLabelVisible: _hasUnseenPrefDot,
                                  backgroundColor: primary,
                                  child: Icon(
                                    Icons.tune_rounded,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF101B3A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          AppTabBar(
                            labels: _FeedFilter.values
                                .map((f) => f.label)
                                .toList(),
                            selectedIndex: _filter.index,
                            scrollable: true,
                            onChanged: (idx) => setState(
                              () => _filter = _FeedFilter.values[idx],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Fil scrollable
                    Expanded(
                      child: RefreshIndicator(
                        color: primary,
                        onRefresh: _loadFeed,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            20,
                            16,
                            20,
                            showRightPanel ? 32 : 116,
                          ),
                          children: buildFeedBody(includeComposerCard: true),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Panneau latéral droit (>= 1280 px)
          if (showRightPanel) ...[
            const SizedBox(width: 8),
            DecouvrirRightPanel(
              dataSaver: _dataSaver,
              onToggleDataSaver: (v) async {
                await SocialPostsService.setDataSaverEnabled(v);
                if (mounted) setState(() => _dataSaver = v);
              },
              onOpenAi: () => context.push('/ngenou-chat'),
              onExploreCourses: widget.onExploreCourses ?? () {},
              onOpenQuotidien: widget.onOpenQuotidien ?? () {},
            ),
          ],
        ],
      ),
    );
  }
}

/// Apparition douce en fondu + léger glissement vertical (<= 240 ms).
class _AnimatedFeedItem extends StatelessWidget {
  final int index;
  final Widget child;

  const _AnimatedFeedItem({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final delayMs = (index.clamp(0, 5) * 35);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 200 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (_, value, c) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1.0 - value) * 10),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _PreferenceToggleRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PreferenceToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final primary = scheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.subtleSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: tokens.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            activeThumbColor: scheme.onPrimary,
            activeTrackColor: primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
