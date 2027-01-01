import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/edu_games_service.dart';
import '../../../core/widgets/app_empty_state.dart';
import 'engines/game_2048_page.dart';
import 'engines/memory_match_page.dart';
import 'engines/quick_math_blitz_page.dart';
import 'engines/snake_math_game_page.dart';
import 'engines/wordle_game_page.dart';
import 'widgets/game_cover_art.dart';

/// Page principale des mini-jeux éducatifs téléchargeables (depuis www.ngenou.top
/// avec repli automatique vers Assets-Ngenou).
///
/// Règle de visibilité : déblocage cumulatif vers le bas uniquement.
/// Un utilisateur de niveau supérieur voit toujours les jeux des niveaux inférieurs,
/// jamais l'inverse.
class GamesHubPage extends StatefulWidget {
  final String? initialGameId;

  const GamesHubPage({super.key, this.initialGameId});

  @override
  State<GamesHubPage> createState() => _GamesHubPageState();
}

class _GamesHubPageState extends State<GamesHubPage> {
  final EduGamesService _service = EduGamesService.instance;
  int? _selectedRank; // null = Tous les niveaux débloqués
  bool _initialHandled = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    await _service.init();
    if (!mounted || _initialHandled) return;
    final targetId = widget.initialGameId;
    if (targetId != null && targetId.isNotEmpty) {
      _initialHandled = true;
      final game = _service.findById(targetId);
      if (game != null &&
          GameLevelRank.isUnlocked(
            userRank: _service.userRank,
            minLevelRank: game.minLevelRank,
          ) &&
          game.isInstalled) {
        await _launchGame(game);
      }
    }
  }

  Future<void> _downloadAndFeedback(EduGameDefinition game) async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tRead('games.web_download_unsupported'))),
      );
      return;
    }
    final ok = await _service.downloadGame(game);
    if (!mounted) return;
    final lang = Localizations.localeOf(context).languageCode;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? context.tRead('games.installed_ok', {'name': game.titleFor(lang)})
              : context.tRead('games.download_error'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _launchGame(EduGameDefinition game) async {
    final bundle = await _service.loadLocalBundle(game.id);
    if (!mounted) return;
    if (bundle == null) {
      await _downloadAndFeedback(game);
      return;
    }
    Widget page;
    switch (game.engine) {
      case EduGameEngine.snakeMath:
        page = SnakeMathGamePage(game: game, bundle: bundle);
      case EduGameEngine.game2048:
        page = Edu2048GamePage(game: game, bundle: bundle);
      case EduGameEngine.wordle:
        page = WordleGamePage(game: game, bundle: bundle);
      case EduGameEngine.memoryMatch:
        page = MemoryMatchGamePage(game: game, bundle: bundle);
      case EduGameEngine.quickMath:
        page = QuickMathBlitzPage(game: game, bundle: bundle);
      case EduGameEngine.unknown:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tRead('games.engine_unsupported'))),
        );
        return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  Future<void> _confirmUninstall(EduGameDefinition game) async {
    final lang = Localizations.localeOf(context).languageCode;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('games.uninstall_title')),
        content: Text(
          ctx.tRead('games.uninstall_msg', {'name': game.titleFor(lang)}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('games.uninstall_btn')),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _service.uninstallGame(game.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final unlockedRanks = _service.unlockedLevelRanks;
    final allUnlocked = _service.unlockedGames;
    final filtered = _selectedRank == null
        ? allUnlocked
        : allUnlocked.where((g) => g.minLevelRank == _selectedRank).toList();
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(context.t('games.page_title')),
        actions: [
          IconButton(
            tooltip: context.t('games.refresh_catalog'),
            onPressed: _service.isLoading
                ? null
                : () => _service.refreshCatalog(silent: false),
            icon: _service.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _service.refreshCatalog(silent: false),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: EdgeInsets.all(isDesktop ? 24 : 16),
              children: [
                // Bandeau Points totaux (sans plafond journalier — prêt pour classement mondial)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              c.primary.withValues(alpha: 0.28),
                              c.cardSurface,
                            ]
                          : [
                              c.primary.withValues(alpha: 0.14),
                              c.cardSurface,
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: c.primary.withValues(alpha: 0.28)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('games.points_banner_title', {
                                'points': '${_service.totalPoints}',
                              }),
                              style: context.text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.t('games.points_banner_sub'),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Filtres par niveau débloqué uniquement
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _LevelFilterChip(
                        label: context.t('games.filter_all'),
                        selected: _selectedRank == null,
                        color: c.primary,
                        onTap: () => setState(() => _selectedRank = null),
                      ),
                      ...unlockedRanks.map(
                        (rank) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _LevelFilterChip(
                            label: context.t(GameLevelRank.l10nKey(rank)),
                            selected: _selectedRank == rank,
                            color: GameLevelRank.accentColor(rank),
                            onTap: () => setState(() => _selectedRank = rank),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                Text(
                  context.t('games.cumulative_hint', {
                    'level': context.t(GameLevelRank.l10nKey(_service.userRank)),
                  }),
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),

                if (_service.isLoading && filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: c.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(color: c.border),
                    ),
                    child: AppEmptyState(
                      icon: Icons.sports_esports_outlined,
                      title: _service.error == 'network'
                          ? context.t('games.offline_catalog_title')
                          : context.t('games.empty_title'),
                      subtitle: _service.error == 'network'
                          ? context.t('games.offline_catalog_sub')
                          : context.t('games.empty_sub'),
                      actionLabel: context.t('games.refresh_catalog'),
                      onAction: () => _service.refreshCatalog(silent: false),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 1060
                          ? 4
                          : (constraints.maxWidth >= 780
                              ? 3
                              : (constraints.maxWidth >= 520 ? 2 : 1));
                      const spacing = 14.0;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (cols - 1)) / cols;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: filtered.map((game) {
                          return SizedBox(
                            width: cardWidth,
                            child: _GamePackCard(
                              game: game,
                              lang: lang,
                              stats: _service.statsFor(game.id),
                              downloading: _service.isDownloading(game.id),
                              progress: _service.downloadProgress(game.id),
                              onPlay: () => _launchGame(game),
                              onDownload: () => _downloadAndFeedback(game),
                              onUninstall: () => _confirmUninstall(game),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _LevelFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: color.withValues(alpha: 0.18),
      checkmarkColor: color,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: selected ? color : c.textSecondary,
      ),
      side: BorderSide(color: selected ? color : c.border),
      backgroundColor: c.cardSurface,
    );
  }
}

class _GamePackCard extends StatelessWidget {
  final EduGameDefinition game;
  final String lang;
  final EduGameStats stats;
  final bool downloading;
  final double progress;
  final VoidCallback onPlay;
  final VoidCallback onDownload;
  final VoidCallback onUninstall;

  const _GamePackCard({
    required this.game,
    required this.lang,
    required this.stats,
    required this.downloading,
    required this.progress,
    required this.onPlay,
    required this.onDownload,
    required this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = game.color;
    final levelColor = GameLevelRank.accentColor(game.minLevelRank);

    return Container(
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: game.isInstalled
              ? accent.withValues(alpha: 0.45)
              : c.border,
        ),
        boxShadow: isDark ? null : AppShadows.cardLight(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bannière illustrée unique par jeu
          SizedBox(
            height: 108,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameCoverArt(game: game, borderRadius: 0),
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      context.t(GameLevelRank.l10nKey(game.minLevelRank)),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                if (game.isInstalled)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.40),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onUninstall,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.titleFor(lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      game.sizeLabel,
                      style: context.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  game.descriptionFor(lang),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                    height: 1.38,
                  ),
                ),
                const SizedBox(height: 12),
                if (stats.playsCount > 0) ...[
                  Text(
                    context.t('games.card_stats', {
                      'best': '${stats.bestScore}',
                      'points': '${stats.totalPoints}',
                    }),
                    style: context.text.labelSmall?.copyWith(
                      color: levelColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (downloading) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress > 0 ? progress : null,
                      minHeight: 7,
                      color: accent,
                      backgroundColor: c.subtleSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(progress * 100).round()}%',
                    style: context.text.labelSmall?.copyWith(color: accent),
                  ),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: game.isInstalled
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: onPlay,
                            icon: const Icon(Icons.play_arrow_rounded, size: 19),
                            label: Text(context.t('games.play')),
                          )
                        : OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                              side: BorderSide(color: accent.withValues(alpha: 0.6)),
                            ),
                            onPressed: onDownload,
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: Text(
                              context.t('games.download_btn', {'size': game.sizeLabel}),
                            ),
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
