import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/edu_games_service.dart';

/// Bandeau horizontal compact de mini-jeux éducatifs affiché dans `Découvrir`.
/// Cliquer sur une carte ou sur « Voir tout » ouvre la page dédiée `/games`.
class DiscoverGamesStrip extends StatefulWidget {
  const DiscoverGamesStrip({super.key});

  @override
  State<DiscoverGamesStrip> createState() => _DiscoverGamesStripState();
}

class _DiscoverGamesStripState extends State<DiscoverGamesStrip> {
  final EduGamesService _service = EduGamesService.instance;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChanged);
    _service.init();
  }

  @override
  void dispose() {
    _service.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final games = _service.unlockedGames.take(4).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
        boxShadow: isDark ? null : AppShadows.cardLight(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.sports_esports_rounded,
                  size: 18,
                  color: c.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('games.discover_title'),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      context.t('games.discover_subtitle'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => context.push('/games'),
                child: Text(context.t('games.see_all')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (games.isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.push('/games'),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.download_for_offline_rounded,
                        size: 20, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.t('games.discover_cta_empty'),
                        style: context.text.bodySmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                  ],
                ),
              ),
            )
          else
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: games.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final game = games[idx];
                  final accent = game.color;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => context.push(
                      '/games?open=${Uri.encodeComponent(game.id)}',
                    ),
                    child: Container(
                      width: 186,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(game.icon, size: 20, color: accent),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  context.t(
                                    GameLevelRank.l10nKey(game.minLevelRank),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Icon(
                                game.isInstalled
                                    ? Icons.play_circle_fill_rounded
                                    : Icons.download_rounded,
                                size: 17,
                                color: accent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            game.titleFor(lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            game.isInstalled
                                ? context.t('games.play')
                                : game.sizeLabel,
                            style: context.text.labelSmall?.copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
