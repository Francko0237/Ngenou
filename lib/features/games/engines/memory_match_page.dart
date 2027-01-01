import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

class _MemCard {
  final int pairId;
  final String label;
  bool flipped = false;
  bool matched = false;

  _MemCard({required this.pairId, required this.label});
}

/// Jeu **Duo Mémoire** : retourner les cartes et associer les paires
/// éducatives (tables, fractions, éléments chimiques, algorithmique…).
class MemoryMatchGamePage extends StatefulWidget {
  final EduGameDefinition game;
  final Map<String, dynamic> bundle;

  const MemoryMatchGamePage({
    super.key,
    required this.game,
    required this.bundle,
  });

  @override
  State<MemoryMatchGamePage> createState() => _MemoryMatchGamePageState();
}

class _MemoryMatchGamePageState extends State<MemoryMatchGamePage> {
  final Random _rng = Random();
  List<_MemCard> _cards = [];
  int? _firstIdx;
  bool _lock = false;
  int _moves = 0;
  int _matches = 0;
  int _combo = 0;
  int _score = 0;
  int _pointsEarned = 0;
  bool _completed = false;
  int _elapsedSec = 0;
  Timer? _timer;
  DateTime _startedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _reset() {
    _timer?.cancel();
    final rawPairs = widget.bundle['pairs'];
    final pairs = <(String, String)>[];
    if (rawPairs is List) {
      for (final p in rawPairs) {
        if (p is List && p.length >= 2) {
          pairs.add((p[0].toString(), p[1].toString()));
        } else if (p is Map && p['a'] != null && p['b'] != null) {
          pairs.add((p['a'].toString(), p['b'].toString()));
        }
      }
    }
    if (pairs.isEmpty) {
      pairs.addAll(const [
        ('2×3', '6'),
        ('4×5', '20'),
        ('6×7', '42'),
        ('8×9', '72'),
        ('3×9', '27'),
        ('7×7', '49'),
      ]);
    }
    pairs.shuffle(_rng);
    final selected = pairs.take(6).toList();
    final deck = <_MemCard>[];
    for (int i = 0; i < selected.length; i++) {
      deck.add(_MemCard(pairId: i, label: selected[i].$1));
      deck.add(_MemCard(pairId: i, label: selected[i].$2));
    }
    deck.shuffle(_rng);

    _cards = deck;
    _firstIdx = null;
    _lock = false;
    _moves = 0;
    _matches = 0;
    _combo = 0;
    _score = 0;
    _pointsEarned = 0;
    _completed = false;
    _elapsedSec = 0;
    _startedAt = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_completed) {
        setState(() => _elapsedSec++);
      }
    });
    setState(() {});
  }

  void _tapCard(int idx) {
    if (_lock || _completed) return;
    final card = _cards[idx];
    if (card.flipped || card.matched) return;

    ChatSoundService.instance.playFlip();
    setState(() => card.flipped = true);

    if (_firstIdx == null) {
      _firstIdx = idx;
      return;
    }

    final firstIdx = _firstIdx!;
    _firstIdx = null;
    _moves++;

    if (_cards[firstIdx].pairId == card.pairId) {
      _combo++;
      _matches++;
      _score += 25 + min(30, (_combo - 1) * 10);
      ChatSoundService.instance.playCorrect();
      setState(() {
        _cards[firstIdx].matched = true;
        card.matched = true;
      });
      if (_matches == _cards.length ~/ 2) {
        _finish();
      }
    } else {
      _combo = 0;
      _lock = true;
      ChatSoundService.instance.playWrong();
      Future.delayed(const Duration(milliseconds: 680), () {
        if (!mounted) return;
        setState(() {
          _cards[firstIdx].flipped = false;
          card.flipped = false;
          _lock = false;
        });
      });
    }
  }

  void _finish() {
    _timer?.cancel();
    _completed = true;
    final bonus = max(0, 60 - _elapsedSec) + max(0, (14 - _moves) * 8);
    _score += bonus.toInt();
    _pointsEarned = max(widget.game.basePoints, _score ~/ 8);
    final duration = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 7200);
    ChatSoundService.instance.playSuccess();
    EduGamesService.instance.recordSession(
      EduGameSessionResult(
        gameId: widget.game.id,
        engine: widget.game.engine,
        levelRank: widget.game.minLevelRank,
        score: _score,
        pointsEarned: _pointsEarned,
        durationSeconds: duration,
        won: true,
        playedAt: DateTime.now().toUtc(),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final accent = widget.game.color;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        title: Text(widget.game.titleFor(lang)),
        actions: [
          IconButton(
            tooltip: context.t('games.restart'),
            onPressed: _reset,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, viewport) {
          final isWide = viewport.maxWidth >= 860;

          final statsCard = Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: c.cardSurface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: c.border),
            ),
            child: isWide
                ? Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: _MemStat(label: context.t('games.score'), value: '$_score', color: accent)),
                          Expanded(child: _MemStat(label: context.t('games.pairs_found'), value: '$_matches/${_cards.length ~/ 2}', color: c.success)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(child: _MemStat(label: context.t('games.moves'), value: '$_moves', color: c.info)),
                          Expanded(child: _MemStat(label: context.t('games.time'), value: '${_elapsedSec}s', color: c.textPrimary)),
                        ],
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _MemStat(label: context.t('games.score'), value: '$_score', color: accent),
                      _MemStat(label: context.t('games.pairs_found'), value: '$_matches/${_cards.length ~/ 2}', color: c.success),
                      _MemStat(label: context.t('games.moves'), value: '$_moves', color: c.info),
                      _MemStat(label: context.t('games.time'), value: '${_elapsedSec}s', color: c.textPrimary),
                    ],
                  ),
          );

          final grid = GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isWide ? 4 : 3,
              crossAxisSpacing: isWide ? 14 : 10,
              mainAxisSpacing: isWide ? 14 : 10,
              childAspectRatio: isWide ? 1.05 : 0.92,
            ),
            itemCount: _cards.length,
            itemBuilder: (_, idx) {
              final card = _cards[idx];
              final faceUp = card.flipped || card.matched;
              return GestureDetector(
                onTap: () => _tapCard(idx),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: faceUp
                        ? LinearGradient(
                            colors: card.matched
                                ? [const Color(0xFF10B981), const Color(0xFF059669)]
                                : [accent, Color.lerp(accent, Colors.black, 0.14)!],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : LinearGradient(
                            colors: isDark
                                ? [const Color(0xFF1E293B), const Color(0xFF334155)]
                                : [const Color(0xFFE2E8F0), const Color(0xFFCBD5E1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: faceUp
                          ? Colors.white.withValues(alpha: 0.45)
                          : c.border,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (faceUp ? accent : Colors.black)
                            .withValues(alpha: faceUp ? 0.28 : 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: faceUp
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            card.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: isWide ? 22 : 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        )
                      : Icon(
                          Icons.help_outline_rounded,
                          size: isWide ? 38 : 32,
                          color: isDark ? Colors.white54 : Colors.black38,
                        ),
                ),
              );
            },
          );

          final completedCard = Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.success.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: c.success.withValues(alpha: 0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.t('games.points_earned', {
                    'score': '$_score',
                    'points': '$_pointsEarned',
                  }),
                  textAlign: TextAlign.center,
                  style: context.text.titleSmall?.copyWith(
                    color: c.success,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _reset,
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(context.t('games.play_again')),
                ),
              ],
            ),
          );

          if (isWide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1020),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: grid),
                      const SizedBox(width: 28),
                      SizedBox(
                        width: 280,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            statsCard,
                            const SizedBox(height: 14),
                            if (_completed)
                              completedCard
                            else
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                ),
                                onPressed: _reset,
                                icon: const Icon(Icons.refresh_rounded, size: 19),
                                label: Text(context.t('games.restart')),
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

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  statsCard,
                  const SizedBox(height: 16),
                  grid,
                  if (_completed) ...[
                    const SizedBox(height: 18),
                    completedCard,
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MemStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MemStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        Text(label, style: context.text.labelSmall?.copyWith(color: c.textSecondary, fontSize: 10.5)),
        Text(value, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: color)),
      ],
    );
  }
}
