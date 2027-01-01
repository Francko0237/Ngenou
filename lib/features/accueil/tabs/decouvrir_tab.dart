import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/social_post.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../core/services/adaptive_feed_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/media_sources_service.dart';
import '../../../core/services/social_posts_service.dart';
import '../../../core/services/social_profile_service.dart';
import '../../../core/design/design_system.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_chip.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_switch_tile.dart';
import '../../../core/widgets/app_tab_bar.dart';
import '../../../core/widgets/ngenou_ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../social/post_composer_page.dart';
import '../../social/widgets/media_article_card.dart';
import '../../social/widgets/post_card.dart';
import '../../social/widgets/post_feed_skeleton.dart';
import '../../social/widgets/social_post_card.dart';
import '../widgets/decouvrir_right_panel.dart';
import '../widgets/first_steps_checklist_card.dart';
import '../../games/widgets/discover_games_strip.dart';

enum _FeedFilter {
  forYou('discover.filter_for_you'),
  following('discover.filter_following'),
  questions('discover.filter_questions'),
  creations('discover.filter_creations');

  final String key;
  const _FeedFilter(this.key);

  String localized(BuildContext context) => context.t(key);
}

class DecouvrirTab extends StatefulWidget {
  final String username;
  final String? avatarUrl;
  final VoidCallback? onExploreCourses;
  final VoidCallback? onOpenCommunity;
  final VoidCallback? onOpenQuotidien;
  final ValueListenable<int>? composerSignal;
  final GlobalKey? optionsKey;
  final GlobalKey? publishKey;
  final GlobalKey? aiCardKey;

  const DecouvrirTab({
    super.key,
    required this.username,
    this.avatarUrl,
    this.onExploreCourses,
    this.onOpenCommunity,
    this.onOpenQuotidien,
    this.composerSignal,
    this.optionsKey,
    this.publishKey,
    this.aiCardKey,
  });

  @override
  State<DecouvrirTab> createState() => _DecouvrirTabState();
}

class _DecouvrirTabState extends State<DecouvrirTab> {
  bool _loading = true;
  bool _dataSaver = false;
  bool _isOfflineMode = false;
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

  Future<void> _loadFeed({bool forceRefresh = false}) async {
    // 1. Affichage instantané du cache disque si la liste est encore vide
    if (!forceRefresh && _allPosts.isEmpty) {
      final cachedPosts = await SocialPostsService.getCachedPublicFeed();
      if (cachedPosts.isNotEmpty && mounted) {
        final rankedCached = await AdaptiveFeedService.rankForYou(
          posts: cachedPosts,
          followingIds: _followingIds,
        );
        if (mounted) {
          setState(() {
            _allPosts = cachedPosts;
            _rankedForYou = rankedCached;
            _loading = false;
          });
        }
      } else if (mounted) {
        setState(() => _loading = true);
      }
    } else if (_allPosts.isEmpty && mounted) {
      setState(() => _loading = true);
    }

    final hasConnection =
        mounted ? context.read<ConnectivityService>().hasConnection : true;
    List<dynamic> results;
    bool offlineFallback = !hasConnection;
    try {
      results = await Future.wait([
        SocialPostsService.fetchPublicFeed(forceRefresh: forceRefresh),
        SocialProfileService.getMyFollowingIds(forceRefresh: forceRefresh),
        SocialPostsService.isDataSaverEnabled(),
        MediaSourcesService.fetchActiveArticles(forceRefresh: forceRefresh),
        AdaptiveFeedService.getMutedTopics(),
        SocialPostsService.getHiddenPostIds(),
      ]);
    } catch (_) {
      offlineFallback = true;
      results = [
        await SocialPostsService.getCachedPublicFeed(),
        _followingIds,
        await SocialPostsService.isDataSaverEnabled(),
        _mediaArticles,
        await AdaptiveFeedService.getMutedTopics(),
        await SocialPostsService.getHiddenPostIds(),
      ];
    }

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
        _isOfflineMode = offlineFallback;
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
          final c = ctx.colors;

          return AppBottomSheet(
            title: ctx.t('discover.prefs_title'),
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
                      return AppSwitchTile(
                        icon: Icons.center_focus_strong_rounded,
                        title: sheetCtx.t('settings.focus_mode'),
                        subtitle: sheetCtx.t('discover.focus_mode_sub'),
                        value: themeProvider.isFocusMode,
                        onChanged: (v) => themeProvider.toggleFocusMode(v),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  AppSwitchTile(
                    icon: Icons.data_saver_on_rounded,
                    iconColor: c.success,
                    title: ctx.t('discover.eco_mode'),
                    subtitle: ctx.t('discover.eco_mode_sub'),
                    value: _dataSaver,
                    onChanged: (v) async {
                      await SocialPostsService.setDataSaverEnabled(v);
                      setSheetState(() => _dataSaver = v);
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 18),
                  Divider(height: 1, color: c.border),
                  const SizedBox(height: 16),
                  Text(
                    ctx.t('discover.prefs_themes'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PostType.values.map((t) {
                      final active = !_mutedTopics.contains(t.value);
                      return AppChip(
                        label: t.label,
                        selected: active,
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
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _hiddenPostIds.isEmpty
                              ? ctx.t('discover.hidden_none')
                              : ctx.t('discover.hidden_count', {'count': '${_hiddenPostIds.length}'}),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textSecondary,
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
                          label: Text(ctx.t('discover.unhide_all')),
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

  Widget _buildOfflineMoreCard(AppColorTokens tokens, Color primary) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 20),
      child: PostCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.warning.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wifi_off_rounded,
                  color: tokens.warning,
                  size: 22,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                context.t('discover.offline_more_title'),
                style: context.text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                context.t('discover.offline_more_msg'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await context.read<ConnectivityService>().recheck();
                  if (mounted) await _loadFeed(forceRefresh: true);
                },
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(context.t('common.retry')),
              ),
            ],
          ),
        ),
      ),
    );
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
    final tokens = context.colors;
    final offlineNow =
        _isOfflineMode || !context.watch<ConnectivityService>().hasConnection;
    final primary = scheme.primary;
    final isFocusMode = context.watch<ThemeProvider>().isFocusMode;
    final items = _filteredPosts;
    final isDesktop = context.isDesktop;
    final showRightPanel = context.isLargeDesktop;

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
                Text(
                  context.t('discover.focus_active_title'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  context.t('discover.focus_active_desc'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.textSecondary),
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
                        label: Text(context.t('discover.go_to_courses')),
                      ),
                    OutlinedButton(
                      onPressed: _toggleFocusMode,
                      child: Text(context.t('discover.disable_focus')),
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
            key: widget.publishKey,
            onTap: _openComposer,
            child: Row(
              children: [
                UserAvatar(
                  name: widget.username,
                  avatarUrl: widget.avatarUrl ?? AuthService.cachedAvatarUrl,
                  radius: 20,
                ),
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
                      border: Border.all(color: tokens.border),
                    ),
                    child: Text(
                      context.t('discover.composer_hint'),
                      style: TextStyle(
                        fontSize: 13.5,
                        color: tokens.textSecondary,
                      ),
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
        FirstStepsChecklistCard(
          onExploreCourses: widget.onExploreCourses,
          onOpenCommunity: widget.onOpenCommunity,
          onOpenQuotidien: widget.onOpenQuotidien,
        ),
        const SizedBox(height: 12),
        if (!isDesktop) ...[
          AppTabBar(
            labels: _FeedFilter.values
                .map((f) => f.localized(context))
                .toList(),
            selectedIndex: _filter.index,
            scrollable: true,
            onChanged: (idx) => setState(() => _filter = _FeedFilter.values[idx]),
          ),
          const SizedBox(height: 14),
        ],
        const DiscoverGamesStrip(),
        if (_loading)
          const PostFeedSkeleton(count: 3)
        else if (_filter == _FeedFilter.forYou &&
            _rankedForYou.isEmpty &&
            _mediaArticles.isEmpty)
          PostCard(
            child: AppEmptyState(
              icon: Icons.explore_outlined,
              title: context.t('discover.empty_title'),
              subtitle: context.t('discover.empty_sub'),
              actionLabel:
                  (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                  ? context.t('discover.manage_filters')
                  : context.t('nav.publish'),
              onAction: (_mutedTopics.isNotEmpty || _hiddenPostIds.isNotEmpty)
                  ? _openFeedPreferencesSheet
                  : _openComposer,
            ),
          )
        else if (_filter != _FeedFilter.forYou && items.isEmpty)
          PostCard(
            child: AppEmptyState(
              icon: Icons.explore_outlined,
              title: _filter == _FeedFilter.following
                  ? context.t('discover.empty_following')
                  : context.t('discover.empty_filter_title'),
              subtitle: _filter == _FeedFilter.following
                  ? context.t('discover.empty_following_sub')
                  : context.t('discover.empty_filter_sub'),
              actionLabel: context.t('nav.publish'),
              onAction: _openComposer,
            ),
          )
        else if (_filter == _FeedFilter.forYou) ...[
          ...List.generate(
            offlineNow && _rankedForYou.length > 3 ? 3 : _rankedForYou.length,
            (idx) {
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
            },
          ),
          if (!offlineNow && _mediaArticles.isNotEmpty)
            ..._mediaArticles.map(
              (art) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: MediaArticleCard(article: art),
              ),
            ),
          if (offlineNow)
            _buildOfflineMoreCard(tokens, primary),
        ] else ...[
          ...List.generate(
            offlineNow && items.length > 3 ? 3 : items.length,
            (idx) {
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
            },
          ),
          if (offlineNow)
            _buildOfflineMoreCard(tokens, primary),
        ],
      ];
    }

    // ── VERSION MOBILE (< 1024 px) — STRICTEMENT IDENTIQUE ─────────────────
    if (!isDesktop) {
      return RefreshIndicator(
        color: primary,
        onRefresh: () => _loadFeed(forceRefresh: true),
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
                                context.t('discover.greeting', {'name': widget.username}),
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
                                context.t('discover.subtitle'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: widget.optionsKey,
                          tooltip: context.t('discover.options_tooltip'),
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
                          label: Text(
                            context.t('nav.publish'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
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
                          bottom: BorderSide(color: tokens.border),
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
                                      context.t('discover.greeting', {'name': widget.username}),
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
                                      context.t('discover.subtitle'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: widget.optionsKey,
                                tooltip: context.t('discover.options_tooltip'),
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
                                .map((f) => f.localized(context))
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
                        onRefresh: () => _loadFeed(forceRefresh: true),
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
              aiCardKey: widget.aiCardKey,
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
