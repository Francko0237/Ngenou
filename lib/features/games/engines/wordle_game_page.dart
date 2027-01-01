import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

class _ScrambleWord {
  final String word;
  final String hint;
  const _ScrambleWord(this.word, this.hint);
}

class _TilePick {
  final int poolIdx;
  final String letter;
  const _TilePick(this.poolIdx, this.letter);
}

/// Jeu **Mot Express** (Lettres mêlées arcade) : remplace l'ancien Wordle jugé
/// peu ludique. L'élève lit l'indice, touche les lettres mélangées pour reformer
/// le mot avant la fin du chrono, enchaîne les combos et gagne des points sans plafond.
class WordleGamePage extends StatefulWidget {
  final EduGameDefinition game;
  final Map<String, dynamic> bundle;

  const WordleGamePage({
    super.key,
    required this.game,
    required this.bundle,
  });

  @override
  State<WordleGamePage> createState() => _WordleGamePageState();
}

class _WordleGamePageState extends State<WordleGamePage> {
  static const int _roundSeconds = 60;
  final Random _rng = Random();

  bool _initialized = false;
  List<_ScrambleWord> _pool = [];
  int _cursor = 0;

  String _target = 'LIVRE';
  String _hint = '';
  List<String> _shuffled = [];
  List<bool> _used = [];
  List<_TilePick?> _slots = [];
  bool _hintRevealed = false;
  bool _wrongShake = false;
  bool _correctFlash = false;

  Timer? _timer;
  int _secondsLeft = _roundSeconds;
  int _score = 0;
  int _solved = 0;
  int _combo = 0;
  int _lives = 3;
  bool _gameOver = false;
  int _pointsEarned = 0;
  DateTime _startedAt = DateTime.now();

  List<_ScrambleWord> _loadWords(String lang) {
    final wordsByLang = widget.bundle['words_by_lang'];
    dynamic rawList;
    if (wordsByLang is Map) {
      rawList = wordsByLang[lang] ?? wordsByLang['fr'] ?? wordsByLang['en'];
    }
    rawList ??= widget.bundle['words'];
    final out = <_ScrambleWord>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map && item['word'] != null) {
          final w = _normalize(item['word'].toString());
          if (w.length >= 3 && w.length <= 9) {
            out.add(_ScrambleWord(w, (item['hint'] ?? '').toString()));
          }
        } else if (item is String) {
          final w = _normalize(item);
          if (w.length >= 3 && w.length <= 9) {
            out.add(_ScrambleWord(w, ''));
          }
        }
      }
    }
    if (out.isEmpty) {
      out.addAll(const [
        _ScrambleWord('LIVRE', 'Objet plein de pages pour lire et apprendre.'),
        _ScrambleWord('SAVOIR', 'Ce que l’on acquiert en étudiant.'),
        _ScrambleWord('ECOLE', 'Lieu où l’on apprend chaque jour.'),
      ]);
    }
    out.shuffle(_rng);
    return out;
  }

  static String _normalize(String s) {
    var out = s.trim().toUpperCase();
    const map = {
      'À': 'A', 'Â': 'A', 'Ä': 'A', 'Á': 'A', 'Ã': 'A',
      'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E',
      'Î': 'I', 'Ï': 'I', 'Í': 'I',
      'Ô': 'O', 'Ö': 'O', 'Ó': 'O', 'Õ': 'O',
      'Ù': 'U', 'Û': 'U', 'Ü': 'U', 'Ú': 'U',
      'Ç': 'C', 'Ñ': 'N',
    };
    map.forEach((k, v) => out = out.replaceAll(k, v));
    return out.replaceAll(RegExp(r'[^A-Z]'), '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _startNewGame();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startNewGame() {
    _timer?.cancel();
    final lang = Localizations.localeOf(context).languageCode;
    _pool = _loadWords(lang);
    _cursor = 0;
    _secondsLeft = _roundSeconds;
    _score = 0;
    _solved = 0;
    _combo = 0;
    _lives = 3;
    _gameOver = false;
    _pointsEarned = 0;
    _startedAt = DateTime.now();
    _loadCurrentWord();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _gameOver) return;
      setState(() {
        _secondsLeft--;
        if (_secondsLeft <= 0) {
          _endGame();
        }
      });
    });
    setState(() {});
  }

  void _loadCurrentWord() {
    final item = _pool[_cursor % _pool.length];
    _target = item.word;
    _hint = item.hint;
    _shuffled = _scrambleLetters(_target);
    _used = List.filled(_shuffled.length, false);
    _slots = List<_TilePick?>.filled(_target.length, null);
    _hintRevealed = false;
    _wrongShake = false;
    _correctFlash = false;
  }

  List<String> _scrambleLetters(String word) {
    final letters = word.split('');
    if (letters.length <= 1) return letters;
    for (int tries = 0; tries < 10; tries++) {
      letters.shuffle(_rng);
      if (letters.join() != word) return letters;
    }
    return letters.reversed.toList();
  }

  void _shuffleRemaining() {
    if (_gameOver) return;
    setState(() {
      _shuffled = _scrambleLetters(_target);
      _used = List.filled(_shuffled.length, false);
      _slots = List<_TilePick?>.filled(_target.length, null);
    });
    ChatSoundService.instance.playFlip();
  }

  void _useHintLetter() {
    if (_gameOver || _hintRevealed) return;
    final emptyIdx = _slots.indexWhere((s) => s == null);
    if (emptyIdx < 0) return;
    final needed = _target[emptyIdx];
    final pickIdx = [
      for (int i = 0; i < _shuffled.length; i++)
        if (!_used[i] && _shuffled[i] == needed) i,
    ].firstOrNull;
    if (pickIdx == null) return;
    ChatSoundService.instance.playFlip();
    setState(() {
      _hintRevealed = true;
      _used[pickIdx] = true;
      _slots[emptyIdx] = _TilePick(pickIdx, needed);
    });
    _checkIfComplete();
  }

  void _skipWord() {
    if (_gameOver) return;
    ChatSoundService.instance.playFlip();
    setState(() {
      _combo = 0;
      _cursor++;
      _loadCurrentWord();
    });
  }

  void _tapPoolTile(int poolIdx) {
    if (_gameOver || _used[poolIdx] || _correctFlash) return;
    final emptyIdx = _slots.indexWhere((s) => s == null);
    if (emptyIdx < 0) return;
    ChatSoundService.instance.playTap();
    setState(() {
      _used[poolIdx] = true;
      _slots[emptyIdx] = _TilePick(poolIdx, _shuffled[poolIdx]);
      _wrongShake = false;
    });
    _checkIfComplete();
  }

  void _tapSlot(int slotIdx) {
    if (_gameOver || _correctFlash) return;
    final pick = _slots[slotIdx];
    if (pick == null) return;
    setState(() {
      _used[pick.poolIdx] = false;
      _slots[slotIdx] = null;
      _wrongShake = false;
    });
  }

  void _checkIfComplete() {
    if (_slots.any((s) => s == null)) return;
    final guess = _slots.map((s) => s!.letter).join();
    if (guess == _target) {
      _combo++;
      _solved++;
      final gained = (20 + _target.length * 4 + min(30, (_combo - 1) * 6) - (_hintRevealed ? 6 : 0))
          .clamp(10, 200)
          .toInt();
      _score += gained;
      _secondsLeft = min(_roundSeconds, _secondsLeft + 4); // bonus temps !
      _correctFlash = true;
      ChatSoundService.instance.playCorrect();
      setState(() {});
      Future.delayed(const Duration(milliseconds: 520), () {
        if (!mounted || _gameOver) return;
        setState(() {
          _cursor++;
          _loadCurrentWord();
        });
      });
    } else {
      _combo = 0;
      _lives--;
      _wrongShake = true;
      ChatSoundService.instance.playWrong();
      setState(() {});
      if (_lives <= 0) {
        Future.delayed(const Duration(milliseconds: 420), () {
          if (mounted && !_gameOver) _endGame();
        });
      } else {
        Future.delayed(const Duration(milliseconds: 420), () {
          if (!mounted || _gameOver) return;
          setState(() {
            _used = List.filled(_shuffled.length, false);
            _slots = List<_TilePick?>.filled(_target.length, null);
            _wrongShake = false;
          });
        });
      }
    }
  }

  void _endGame() {
    _timer?.cancel();
    _gameOver = true;
    final duration = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 7200);
    _pointsEarned = max(
      _solved > 0 ? widget.game.basePoints : 0,
      (_score ~/ 10) + (_solved * 5),
    );
    if (_solved > 0) {
      ChatSoundService.instance.playSuccess();
    } else {
      ChatSoundService.instance.playWrong();
    }
    EduGamesService.instance.recordSession(
      EduGameSessionResult(
        gameId: widget.game.id,
        engine: widget.game.engine,
        levelRank: widget.game.minLevelRank,
        score: _score,
        pointsEarned: _pointsEarned,
        durationSeconds: duration,
        won: _solved >= 3,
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
    final timerRatio = (_secondsLeft / _roundSeconds).clamp(0.0, 1.0);
    final timerColor = _secondsLeft <= 10 ? c.error : accent;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        title: Text(widget.game.titleFor(lang)),
        actions: [
          IconButton(
            tooltip: context.t('games.restart'),
            onPressed: _startNewGame,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // HUD Arcade : chrono, score, combo, vies
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: c.cardSurface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _MiniStat(label: context.t('games.score'), value: '$_score', color: accent),
                        _MiniStat(label: context.t('games.solved'), value: '$_solved', color: c.success),
                        _MiniStat(label: 'Combo', value: '×${max(1, _combo)}', color: c.warning),
                        Row(
                          children: List.generate(
                            3,
                            (i) => Icon(
                              Icons.favorite_rounded,
                              size: 20,
                              color: i < _lives ? c.error : c.divider,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.timer_rounded, size: 16, color: timerColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: timerRatio,
                              minHeight: 7,
                              color: timerColor,
                              backgroundColor: c.subtleSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_secondsLeft}s',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: timerColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_gameOver)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: c.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.emoji_events_rounded, size: 48, color: accent),
                      const SizedBox(height: 10),
                      Text(
                        context.t('games.game_over'),
                        style: context.text.headlineMedium?.copyWith(fontSize: 22),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.t('games.points_earned', {
                          'score': '$_score',
                          'points': '$_pointsEarned',
                        }),
                        style: context.text.bodyMedium?.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        ),
                        onPressed: _startNewGame,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(context.t('games.play_again')),
                      ),
                    ],
                  ),
                )
              else ...[
                // Carte indice
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: isDark ? 0.22 : 0.14),
                        accent.withValues(alpha: isDark ? 0.08 : 0.05),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        context.t('games.scramble_prompt'),
                        style: context.text.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _hint.isNotEmpty ? _hint : '${_target.length} lettres',
                        textAlign: TextAlign.center,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Cases de réponse à remplir
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_slots.length, (i) {
                    final pick = _slots[i];
                    final bg = _correctFlash
                        ? c.success
                        : (_wrongShake
                            ? c.error
                            : (pick != null ? accent : c.cardSurface));
                    final filled = pick != null || _correctFlash || _wrongShake;
                    return GestureDetector(
                      onTap: () => _tapSlot(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: _target.length >= 7 ? 42 : 48,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: filled ? Colors.transparent : accent.withValues(alpha: 0.45),
                            width: 1.8,
                          ),
                          boxShadow: filled
                              ? [
                                  BoxShadow(
                                    color: bg.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          pick?.letter ?? '',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 26),

                // Lettres mélangées cliquables
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_shuffled.length, (i) {
                    final used = _used[i];
                    return AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: used ? 0.22 : 1.0,
                      child: Material(
                        color: c.cardSurface,
                        elevation: used ? 0 : 2,
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: used ? null : () => _tapPoolTile(i),
                          child: Container(
                            width: _shuffled.length >= 7 ? 44 : 50,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: used ? c.border : accent,
                                width: 1.8,
                              ),
                            ),
                            child: Text(
                              _shuffled[i],
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 24),

                // Boutons d'aide fun (Mélanger, Indice, Passer)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _shuffleRemaining,
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: Text(context.t('games.shuffle')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _hintRevealed ? null : _useHintLetter,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(context.t('games.hint_short')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _skipWord,
                        icon: const Icon(Icons.skip_next_rounded, size: 18),
                        label: Text(context.t('games.skip')),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelSmall?.copyWith(color: c.textSecondary, fontSize: 10.5)),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: color, height: 1.1),
        ),
      ],
    );
  }
}
