import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

enum _Dir { up, down, left, right }

class _MathChallenge {
  final String prompt;
  final String answer;
  final List<String> distractors;

  const _MathChallenge({
    required this.prompt,
    required this.answer,
    required this.distractors,
  });
}

class _FoodCell {
  final Point<int> pos;
  final String label;
  final bool isCorrect;

  const _FoodCell({
    required this.pos,
    required this.label,
    required this.isCorrect,
  });
}

/// Jeu Snake Math : le serpent doit manger la bonne réponse et éviter les pièges.
/// Tout le contenu (mode, règles, questions personnalisées) provient du `bundle.json`
/// téléchargé depuis le site / Assets-Ngenou.
class SnakeMathGamePage extends StatefulWidget {
  final EduGameDefinition game;
  final Map<String, dynamic> bundle;

  const SnakeMathGamePage({
    super.key,
    required this.game,
    required this.bundle,
  });

  @override
  State<SnakeMathGamePage> createState() => _SnakeMathGamePageState();
}

class _SnakeMathGamePageState extends State<SnakeMathGamePage> {
  static const int _gridSize = 14;
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  List<Point<int>> _snake = [];
  _Dir _dir = _Dir.right;
  _Dir _nextDir = _Dir.right;
  List<_FoodCell> _foods = [];
  _MathChallenge _challenge = const _MathChallenge(
    prompt: '1 + 1 = ?',
    answer: '2',
    distractors: ['3', '4'],
  );

  Timer? _timer;
  bool _running = false;
  bool _paused = false;
  bool _gameOver = false;
  int _score = 0;
  int _combo = 0;
  int _lives = 3;
  int _correctCount = 0;
  int _pointsEarned = 0;
  DateTime? _startedAt;
  String? _statusFlash;
  bool _flashGood = true;

  String get _mode => (widget.bundle['mode'] ?? 'arithmetic').toString();
  int get _baseTickMs =>
      ((widget.bundle['tick_ms'] as num?)?.toInt() ?? 260).clamp(150, 420);

  @override
  void initState() {
    super.initState();
    _resetGame(autoStart: false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetGame({bool autoStart = true}) {
    _timer?.cancel();
    const mid = _gridSize ~/ 2;
    _snake = [
      const Point(mid, mid),
      const Point(mid - 1, mid),
      const Point(mid - 2, mid),
    ];
    _dir = _Dir.right;
    _nextDir = _Dir.right;
    _score = 0;
    _combo = 0;
    _lives = 3;
    _correctCount = 0;
    _pointsEarned = 0;
    _gameOver = false;
    _paused = false;
    _statusFlash = null;
    _startedAt = DateTime.now();
    _spawnRound();
    _running = autoStart;
    if (autoStart) {
      _startLoop();
    }
    setState(() {});
  }

  void _startLoop() {
    _timer?.cancel();
    final speedBonus = min(90, _correctCount * 6);
    final ms = (_baseTickMs - speedBonus).clamp(130, 420);
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) => _tick());
  }

  void _togglePause() {
    if (_gameOver) return;
    if (!_running) {
      setState(() {
        _running = true;
        _paused = false;
        _startedAt ??= DateTime.now();
      });
      _startLoop();
      return;
    }
    setState(() => _paused = !_paused);
    if (_paused) {
      _timer?.cancel();
    } else {
      _startLoop();
    }
  }

  void _setDirection(_Dir d) {
    if ((_dir == _Dir.up && d == _Dir.down) ||
        (_dir == _Dir.down && d == _Dir.up) ||
        (_dir == _Dir.left && d == _Dir.right) ||
        (_dir == _Dir.right && d == _Dir.left)) {
      return;
    }
    _nextDir = d;
    if (!_running && !_gameOver) {
      setState(() {
        _running = true;
        _paused = false;
        _startedAt ??= DateTime.now();
      });
      _startLoop();
    }
  }

  _MathChallenge _generateChallenge() {
    final customList = widget.bundle['questions'];
    if (customList is List && customList.isNotEmpty) {
      final raw = customList[_rng.nextInt(customList.length)];
      if (raw is Map) {
        final prompt = (raw['prompt'] ?? '?').toString();
        final answer = (raw['answer'] ?? '0').toString();
        final wrongs = (raw['distractors'] as List?)
                ?.map((e) => e.toString())
                .where((w) => w != answer)
                .take(2)
                .toList() ??
            ['0', '1'];
        return _MathChallenge(prompt: prompt, answer: answer, distractors: wrongs);
      }
    }

    final maxNum = ((widget.bundle['max_number'] as num?)?.toInt() ?? 12).clamp(6, 50);
    switch (_mode) {
      case 'multiples':
        final base = 2 + _rng.nextInt(min(10, maxNum - 1));
        final ans = base * (2 + _rng.nextInt(9));
        int d1 = ans + 1 + _rng.nextInt(base - 1);
        int d2 = ans - 1 - _rng.nextInt(max(1, base - 2));
        if (d1 % base == 0) d1 += 1;
        if (d2 % base == 0 || d2 <= 0) d2 = ans + base + 1;
        return _MathChallenge(
          prompt: context.tRead('games.snake_multiple_of', {'n': '$base'}),
          answer: '$ans',
          distractors: ['$d1', '$d2'],
        );
      case 'relatifs':
        final a = _rng.nextInt(maxNum * 2 + 1) - maxNum;
        final b = _rng.nextInt(maxNum * 2 + 1) - maxNum;
        final isSub = _rng.nextBool();
        final ans = isSub ? a - b : a + b;
        final bStr = b < 0 ? '($b)' : '$b';
        return _MathChallenge(
          prompt: '$a ${isSub ? '−' : '+'} $bStr = ?',
          answer: '$ans',
          distractors: ['${ans + (_rng.nextBool() ? 2 : -2)}', '${-ans == ans ? ans + 3 : -ans}'],
        );
      case 'powers':
        final base = 2 + _rng.nextInt(5);
        final exp = base == 2 ? (2 + _rng.nextInt(6)) : (2 + _rng.nextInt(2));
        final ans = pow(base, exp).toInt();
        final expChar = switch (exp) {
          2 => '²',
          3 => '³',
          _ => '^$exp',
        };
        return _MathChallenge(
          prompt: '$base$expChar = ?',
          answer: '$ans',
          distractors: ['${ans + base}', '${max(1, ans - base * 2)}'],
        );
      default:
        final ops = (widget.bundle['ops'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const ['+', '-', '*'];
        final op = ops[_rng.nextInt(ops.length)];
        int a = 1 + _rng.nextInt(maxNum);
        int b = 1 + _rng.nextInt(maxNum);
        int ans;
        String sym;
        if (op == '-') {
          if (b > a) {
            final tmp = a;
            a = b;
            b = tmp;
          }
          ans = a - b;
          sym = '−';
        } else if (op == '*') {
          a = 2 + _rng.nextInt(min(11, maxNum));
          b = 2 + _rng.nextInt(min(11, maxNum));
          ans = a * b;
          sym = '×';
        } else {
          ans = a + b;
          sym = '+';
        }
        final set = <String>{'$ans'};
        final wrongs = <String>[];
        while (wrongs.length < 2) {
          final delta = (_rng.nextInt(5) + 1) * (_rng.nextBool() ? 1 : -1);
          final cand = max(0, ans + delta).toString();
          if (set.add(cand)) wrongs.add(cand);
        }
        return _MathChallenge(
          prompt: '$a $sym $b = ?',
          answer: '$ans',
          distractors: wrongs,
        );
    }
  }

  void _spawnRound() {
    _challenge = _generateChallenge();
    final occupied = _snake.toSet();
    final foods = <_FoodCell>[];
    final entries = <(String, bool)>[
      (_challenge.answer, true),
      ..._challenge.distractors.take(2).map((d) => (d, false)),
    ];

    for (final (label, isCorrect) in entries) {
      Point<int> pos;
      var tries = 0;
      do {
        pos = Point(_rng.nextInt(_gridSize), _rng.nextInt(_gridSize));
        tries++;
      } while ((occupied.contains(pos) ||
              _nearHead(pos)) &&
          tries < 120);
      occupied.add(pos);
      foods.add(_FoodCell(pos: pos, label: label, isCorrect: isCorrect));
    }
    _foods = foods;
  }

  bool _nearHead(Point<int> p) {
    if (_snake.isEmpty) return false;
    final h = _snake.first;
    return (p.x - h.x).abs() + (p.y - h.y).abs() <= 1;
  }

  void _tick() {
    if (!mounted || _paused || _gameOver) return;
    _dir = _nextDir;
    final head = _snake.first;
    final next = switch (_dir) {
      _Dir.up => Point(head.x, (head.y - 1 + _gridSize) % _gridSize),
      _Dir.down => Point(head.x, (head.y + 1) % _gridSize),
      _Dir.left => Point((head.x - 1 + _gridSize) % _gridSize, head.y),
      _Dir.right => Point((head.x + 1) % _gridSize, head.y),
    };

    if (_snake.contains(next)) {
      _endGame();
      return;
    }

    _FoodCell? hit;
    for (final f in _foods) {
      if (f.pos == next) {
        hit = f;
        break;
      }
    }

    setState(() {
      _snake.insert(0, next);
      if (hit != null && hit.isCorrect) {
        _combo++;
        _correctCount++;
        final gained = 10 * _combo;
        _score += gained;
        _statusFlash = '+$gained';
        _flashGood = true;
        ChatSoundService.instance.playCorrect();
        _spawnRound();
        _startLoop();
      } else if (hit != null && !hit.isCorrect) {
        _snake.removeLast();
        _combo = 0;
        _lives--;
        _statusFlash = _challenge.answer;
        _flashGood = false;
        ChatSoundService.instance.playWrong();
        if (_lives <= 0) {
          _endGame();
          return;
        }
        _spawnRound();
      } else {
        _snake.removeLast();
      }
    });
  }

  void _endGame() {
    _timer?.cancel();
    _running = false;
    _gameOver = true;
    final duration = DateTime.now()
        .difference(_startedAt ?? DateTime.now())
        .inSeconds
        .clamp(1, 7200);
    // Aucun plafond journalier : chaque partie rapporte des points réels.
    _pointsEarned = max(0, widget.game.basePoints * _correctCount ~/ 2 + (_score ~/ 25));
    if (_correctCount > 0 && _pointsEarned < widget.game.basePoints) {
      _pointsEarned = widget.game.basePoints;
    }

    if (_score > 0) {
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
        won: _correctCount >= 3,
        playedAt: DateTime.now().toUtc(),
      ),
    );
    setState(() {});
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW) {
      _setDirection(_Dir.up);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS) {
      _setDirection(_Dir.down);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA) {
      _setDirection(_Dir.left);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) {
      _setDirection(_Dir.right);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space) {
      _togglePause();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lang = Localizations.localeOf(context).languageCode;
    final accent = widget.game.color;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          backgroundColor: c.cardSurface,
          elevation: 0,
          title: Text(widget.game.titleFor(lang)),
          actions: [
            IconButton(
              tooltip: _paused
                  ? context.t('games.resume')
                  : context.t('games.pause'),
              onPressed: _gameOver ? null : _togglePause,
              icon: Icon(
                (!_running || _paused)
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
              ),
            ),
            IconButton(
              tooltip: context.t('games.restart'),
              onPressed: () => _resetGame(autoStart: true),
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
                // Bandeau scores / vies / combo
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _StatChip(label: context.t('games.score'), value: '$_score', color: accent),
                      _StatChip(label: 'Combo', value: '×${max(1, _combo)}', color: c.info),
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
                ),
                const SizedBox(height: 12),

                // Consigne mathématique courante
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _challenge.prompt,
                          style: context.text.headlineMedium?.copyWith(
                            fontSize: 22,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      if (_statusFlash != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (_flashGood ? c.success : c.error)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            _statusFlash!,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _flashGood ? c.success : c.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Grille de jeu
                AspectRatio(
                  aspectRatio: 1,
                  child: GestureDetector(
                    onPanUpdate: (d) {
                      if (d.delta.distance < 4) return;
                      if (d.delta.dx.abs() > d.delta.dy.abs()) {
                        _setDirection(d.delta.dx > 0 ? _Dir.right : _Dir.left);
                      } else {
                        _setDirection(d.delta.dy > 0 ? _Dir.down : _Dir.up);
                      }
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: c.border, width: 1.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: _gridSize,
                            ),
                            itemCount: _gridSize * _gridSize,
                            itemBuilder: (_, idx) {
                              final x = idx % _gridSize;
                              final y = idx ~/ _gridSize;
                              final pt = Point(x, y);
                              final isHead = _snake.isNotEmpty && _snake.first == pt;
                              final isBody = !isHead && _snake.contains(pt);
                              _FoodCell? food;
                              for (final f in _foods) {
                                if (f.pos == pt) {
                                  food = f;
                                  break;
                                }
                              }
                              final checker = (x + y).isEven;
                              return Container(
                                decoration: BoxDecoration(
                                  color: isHead
                                      ? accent
                                      : isBody
                                          ? accent.withValues(alpha: 0.70)
                                          : (checker
                                              ? Colors.transparent
                                              : (isDark
                                                  ? Colors.white.withValues(alpha: 0.025)
                                                  : Colors.black.withValues(alpha: 0.025))),
                                  borderRadius: BorderRadius.circular(isHead ? 6 : (isBody ? 4 : 0)),
                                ),
                                child: food != null
                                    ? Container(
                                        margin: const EdgeInsets.all(1),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF1E293B)
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: accent, width: 1.4),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Padding(
                                            padding: const EdgeInsets.all(1),
                                            child: Text(
                                              food.label,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                    : null,
                              );
                            },
                          ),
                          if (!_running && !_gameOver)
                            _GameOverlay(
                              title: widget.game.titleFor(lang),
                              subtitle: context.t('games.snake_hint'),
                              buttonLabel: context.t('games.play'),
                              color: accent,
                              onPressed: () {
                                setState(() {
                                  _running = true;
                                  _startedAt = DateTime.now();
                                });
                                _startLoop();
                              },
                            ),
                          if (_gameOver)
                            _GameOverlay(
                              title: context.t('games.game_over'),
                              subtitle: context.t('games.points_earned', {
                                'score': '$_score',
                                'points': '$_pointsEarned',
                              }),
                              buttonLabel: context.t('games.play_again'),
                              color: accent,
                              onPressed: () => _resetGame(autoStart: true),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Contrôles directionnels tactiles (mobiles & confort)
                Center(
                  child: Column(
                    children: [
                      _DirBtn(icon: Icons.keyboard_arrow_up_rounded, onTap: () => _setDirection(_Dir.up)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _DirBtn(icon: Icons.keyboard_arrow_left_rounded, onTap: () => _setDirection(_Dir.left)),
                          const SizedBox(width: 56),
                          _DirBtn(icon: Icons.keyboard_arrow_right_rounded, onTap: () => _setDirection(_Dir.right)),
                        ],
                      ),
                      _DirBtn(icon: Icons.keyboard_arrow_down_rounded, onTap: () => _setDirection(_Dir.down)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatChip({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelSmall?.copyWith(color: c.textSecondary)),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DirBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _DirBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: c.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 48,
            child: Icon(icon, size: 28, color: c.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _GameOverlay extends StatelessWidget {
  final String title;
  final String subtitle;
  final String buttonLabel;
  final Color color;
  final VoidCallback onPressed;

  const _GameOverlay({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.62),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            ),
            onPressed: onPressed,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(buttonLabel),
          ),
        ],
      ),
    );
  }
}
