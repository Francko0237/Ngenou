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

class _SnakeBiome {
  final String nameKey;
  final Color bgA;
  final Color bgB;
  final Color border;
  final Color snakeHead;
  final Color snakeBody;
  final Color snakeTail;
  final Color snakeBelly;
  final Color orbBg;
  final Color orbText;
  final Color decorAccent;
  final bool isDarkDecor;

  const _SnakeBiome({
    required this.nameKey,
    required this.bgA,
    required this.bgB,
    required this.border,
    required this.snakeHead,
    required this.snakeBody,
    required this.snakeTail,
    required this.snakeBelly,
    required this.orbBg,
    required this.orbText,
    required this.decorAccent,
    required this.isDarkDecor,
  });
}

const List<_SnakeBiome> _kSnakeBiomes = [
  // Niveau 1 (0–99 pts) : Prairie Émeraude
  _SnakeBiome(
    nameKey: 'games.biome_meadow',
    bgA: Color(0xFFECFDF5),
    bgB: Color(0xFFD1FAE5),
    border: Color(0xFF10B981),
    snakeHead: Color(0xFF047857),
    snakeBody: Color(0xFF10B981),
    snakeTail: Color(0xFF34D399),
    snakeBelly: Color(0xFFA7F3D0),
    orbBg: Color(0xFFFFFFFF),
    orbText: Color(0xFF064E3B),
    decorAccent: Color(0xFF059669),
    isDarkDecor: false,
  ),
  // Niveau 2 (100–199 pts) : Lagune Azur
  _SnakeBiome(
    nameKey: 'games.biome_lagoon',
    bgA: Color(0xFFECFEFF),
    bgB: Color(0xFFCFFAFE),
    border: Color(0xFF06B6D4),
    snakeHead: Color(0xFF0E7490),
    snakeBody: Color(0xFF0284C7),
    snakeTail: Color(0xFF38BDF8),
    snakeBelly: Color(0xFFBAE6FD),
    orbBg: Color(0xFFFFFFFF),
    orbText: Color(0xFF0C4A6E),
    decorAccent: Color(0xFF0891B2),
    isDarkDecor: false,
  ),
  // Niveau 3 (200–299 pts) : Désert Ambré
  _SnakeBiome(
    nameKey: 'games.biome_desert',
    bgA: Color(0xFFFFFBEB),
    bgB: Color(0xFFFEF3C7),
    border: Color(0xFFF59E0B),
    snakeHead: Color(0xFFB45309),
    snakeBody: Color(0xFFD97706),
    snakeTail: Color(0xFFFBBF24),
    snakeBelly: Color(0xFFFDE68A),
    orbBg: Color(0xFFFFFFFF),
    orbText: Color(0xFF78350F),
    decorAccent: Color(0xFFD97706),
    isDarkDecor: false,
  ),
  // Niveau 4 (300–399 pts) : Nuit Cosmique
  _SnakeBiome(
    nameKey: 'games.biome_cosmos',
    bgA: Color(0xFF1E1B4B),
    bgB: Color(0xFF0F172A),
    border: Color(0xFF8B5CF6),
    snakeHead: Color(0xFF7C3AED),
    snakeBody: Color(0xFFA78BFA),
    snakeTail: Color(0xFF38BDF8),
    snakeBelly: Color(0xFFDDD6FE),
    orbBg: Color(0xFF1E293B),
    orbText: Color(0xFFF8FAFC),
    decorAccent: Color(0xFFA78BFA),
    isDarkDecor: true,
  ),
  // Niveau 5+ (400+ pts) : Aurore Boréale
  _SnakeBiome(
    nameKey: 'games.biome_aurora',
    bgA: Color(0xFF064E3B),
    bgB: Color(0xFF1E1B4B),
    border: Color(0xFF34D399),
    snakeHead: Color(0xFFEC4899),
    snakeBody: Color(0xFF2DD4BF),
    snakeTail: Color(0xFFFBBF24),
    snakeBelly: Color(0xFFFCE7F3),
    orbBg: Color(0xFF0F172A),
    orbText: Color(0xFFFFFFFF),
    decorAccent: Color(0xFF2DD4BF),
    isDarkDecor: true,
  ),
];

/// Jeu Snake Math : serpent organique animé à 60 FPS avec progression
/// visuelle et changement de décor tous les 100 points.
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

class _SnakeMathGamePageState extends State<SnakeMathGamePage>
    with TickerProviderStateMixin {
  static const int _gridSize = 14;
  static const int _pointsPerLevel = 100;
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  late final AnimationController _stepAnim;
  late final AnimationController _tongueAnim;

  List<Point<int>> _prevSnake = [];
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
  int _level = 1;
  int _combo = 0;
  int _lives = 3;
  int _correctCount = 0;
  int _pointsEarned = 0;
  DateTime? _startedAt;
  String? _statusFlash;
  bool _flashGood = true;
  String? _levelUpBanner;
  Timer? _bannerTimer;

  String get _mode => (widget.bundle['mode'] ?? 'arithmetic').toString();
  int get _baseTickMs =>
      ((widget.bundle['tick_ms'] as num?)?.toInt() ?? 260).clamp(155, 420);

  _SnakeBiome get _biome =>
      _kSnakeBiomes[(_level - 1) % _kSnakeBiomes.length];

  @override
  void initState() {
    super.initState();
    _stepAnim = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _baseTickMs),
    )..value = 1.0;
    _tongueAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat();
    _resetGame(autoStart: false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _bannerTimer?.cancel();
    _stepAnim.dispose();
    _tongueAnim.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int get _currentTickMs {
    final speedBonus = min(85, (_level - 1) * 14 + _correctCount * 2);
    return (_baseTickMs - speedBonus).clamp(140, 420);
  }

  void _resetGame({bool autoStart = true}) {
    _timer?.cancel();
    _bannerTimer?.cancel();
    const mid = _gridSize ~/ 2;
    _snake = [
      const Point(mid, mid),
      const Point(mid - 1, mid),
      const Point(mid - 2, mid),
      const Point(mid - 3, mid),
    ];
    _prevSnake = List.of(_snake);
    _dir = _Dir.right;
    _nextDir = _Dir.right;
    _score = 0;
    _level = 1;
    _combo = 0;
    _lives = 3;
    _correctCount = 0;
    _pointsEarned = 0;
    _gameOver = false;
    _paused = false;
    _statusFlash = null;
    _levelUpBanner = null;
    _startedAt = DateTime.now();
    _stepAnim.value = 1.0;
    _spawnRound();
    _running = autoStart;
    if (autoStart) _startLoop();
    setState(() {});
  }

  void _startLoop() {
    _timer?.cancel();
    final ms = _currentTickMs;
    _stepAnim.duration = Duration(milliseconds: ms);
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

    final maxNum =
        (((widget.bundle['max_number'] as num?)?.toInt() ?? 12) + (_level - 1) * 3)
            .clamp(6, 60);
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
          distractors: [
            '${ans + (_rng.nextBool() ? 2 : -2)}',
            '${-ans == ans ? ans + 3 : -ans}',
          ],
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
      } while ((occupied.contains(pos) || _nearHead(pos)) && tries < 140);
      occupied.add(pos);
      foods.add(_FoodCell(pos: pos, label: label, isCorrect: isCorrect));
    }
    _foods = foods;
  }

  bool _nearHead(Point<int> p) {
    if (_snake.isEmpty) return false;
    final h = _snake.first;
    return (p.x - h.x).abs() + (p.y - h.y).abs() <= 2;
  }

  void _tick() {
    if (!mounted || _paused || _gameOver) return;
    _prevSnake = List.of(_snake);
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
        final gained = (15 + min(35, (_combo - 1) * 5)).toInt();
        _score += gained;
        _statusFlash = '+$gained';
        _flashGood = true;

        final nextLevel = (_score ~/ _pointsPerLevel) + 1;
        if (nextLevel > _level) {
          _level = nextLevel;
          final biomeName = context.tRead(_biome.nameKey);
          _levelUpBanner = context.tRead('games.level_up_banner', {
            'level': '$_level',
            'biome': biomeName,
          });
          ChatSoundService.instance.playSuccess();
          _bannerTimer?.cancel();
          _bannerTimer = Timer(const Duration(milliseconds: 2200), () {
            if (mounted) setState(() => _levelUpBanner = null);
          });
          _startLoop();
        } else {
          ChatSoundService.instance.playCorrect();
        }

        _spawnRound();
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

    _stepAnim.forward(from: 0.0);
  }

  void _endGame() {
    _timer?.cancel();
    _running = false;
    _gameOver = true;
    final duration = DateTime.now()
        .difference(_startedAt ?? DateTime.now())
        .inSeconds
        .clamp(1, 7200);
    _pointsEarned = max(
      0,
      widget.game.basePoints * _correctCount ~/ 2 + (_score ~/ 20),
    );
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
    final biome = _biome;
    final levelProgress = (_score % _pointsPerLevel) / _pointsPerLevel;
    final best = max(
      EduGamesService.instance.statsFor(widget.game.id).bestScore,
      _score,
    );

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          backgroundColor: c.cardSurface,
          elevation: 0,
          title: Row(
            children: [
              Expanded(
                child: Text(
                  widget.game.titleFor(lang),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: biome.border.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '${context.t('games.level_short', {'level': '$_level'})} · ${context.t(biome.nameKey)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: biome.border,
                  ),
                ),
              ),
            ],
          ),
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
        body: LayoutBuilder(
          builder: (context, viewport) {
            final isWide = viewport.maxWidth >= 860;

            final hudCard = Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: c.cardSurface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _HudStat(
                        label: context.t('games.score'),
                        value: '$_score',
                        color: biome.border,
                      ),
                      _HudStat(
                        label: context.t('games.best'),
                        value: '$best',
                        color: c.textPrimary,
                      ),
                      _HudStat(
                        label: 'Combo',
                        value: '×${max(1, _combo)}',
                        color: c.warning,
                      ),
                      Row(
                        children: List.generate(
                          3,
                          (i) => Padding(
                            padding: const EdgeInsets.only(left: 2),
                            child: Icon(
                              Icons.favorite_rounded,
                              size: 20,
                              color: i < _lives ? c.error : c.divider,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: levelProgress,
                            minHeight: 6,
                            color: biome.border,
                            backgroundColor: c.subtleSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_score % _pointsPerLevel}/$_pointsPerLevel → ${context.t('games.level_short', {'level': '${_level + 1}'})}',
                        style: context.text.labelSmall?.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );

            final promptCard = AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: isWide ? 18 : 12,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    biome.border.withValues(alpha: 0.22),
                    biome.border.withValues(alpha: 0.08),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: biome.border.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.psychology_rounded, color: biome.border, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _challenge.prompt,
                      style: context.text.headlineMedium?.copyWith(
                        fontSize: isWide ? 26 : 22,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  if (_statusFlash != null)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (_flashGood ? c.success : c.error)
                            .withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        _statusFlash!,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: _flashGood ? c.success : c.error,
                        ),
                      ),
                    ),
                ],
              ),
            );

            final arena = AspectRatio(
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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 550),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: biome.border, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: biome.border.withValues(alpha: 0.22),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      children: [
                        AnimatedBuilder(
                          animation: Listenable.merge([_stepAnim, _tongueAnim]),
                          builder: (_, __) => CustomPaint(
                            painter: _SnakeBoardPainter(
                              gridSize: _gridSize,
                              prevSnake: _prevSnake,
                              snake: _snake,
                              dir: _dir,
                              foods: _foods,
                              t: _stepAnim.value,
                              tonguePhase: _tongueAnim.value,
                              biome: biome,
                              level: _level,
                            ),
                            size: Size.infinite,
                          ),
                        ),
                        if (_levelUpBanner != null)
                          Positioned(
                            top: 14,
                            left: 16,
                            right: 16,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: biome.border.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.26),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Text(
                                _levelUpBanner!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        if (!_running && !_gameOver)
                          _GameOverlay(
                            title: widget.game.titleFor(lang),
                            subtitle: context.t('games.snake_hint'),
                            buttonLabel: context.t('games.play'),
                            color: biome.border,
                            onPressed: () {
                              setState(() {
                                _running = true;
                                _startedAt = DateTime.now();
                              });
                              _startLoop();
                            },
                          ),
                        if (_paused && _running && !_gameOver)
                          _GameOverlay(
                            title: context.t('games.pause'),
                            subtitle: context.t('games.snake_hint'),
                            buttonLabel: context.t('games.resume'),
                            color: biome.border,
                            onPressed: _togglePause,
                          ),
                        if (_gameOver)
                          _GameOverlay(
                            title: context.t('games.game_over'),
                            subtitle: context.t('games.points_earned', {
                              'score': '$_score',
                              'points': '$_pointsEarned',
                            }),
                            buttonLabel: context.t('games.play_again'),
                            color: biome.border,
                            onPressed: () => _resetGame(autoStart: true),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );

            if (isWide) {
              final boardSize = min(
                viewport.maxHeight - 48.0,
                min(viewport.maxWidth - 380.0, 620.0),
              ).clamp(360.0, 620.0);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(width: boardSize, height: boardSize, child: arena),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 310,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            promptCard,
                            const SizedBox(height: 14),
                            hudCard,
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: biome.border,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 13),
                                    ),
                                    onPressed: _gameOver
                                        ? () => _resetGame(autoStart: true)
                                        : _togglePause,
                                    icon: Icon(
                                      _gameOver
                                          ? Icons.replay_rounded
                                          : ((!_running || _paused)
                                              ? Icons.play_arrow_rounded
                                              : Icons.pause_rounded),
                                    ),
                                    label: Text(
                                      _gameOver
                                          ? context.t('games.play_again')
                                          : ((!_running || _paused)
                                              ? context.t('games.play')
                                              : context.t('games.pause')),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                                  ),
                                  onPressed: () => _resetGame(autoStart: true),
                                  child: const Icon(Icons.refresh_rounded, size: 20),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: c.subtleSurface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: c.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.keyboard_rounded, size: 18, color: c.textSecondary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '↑ ↓ ← → / WASD · Space',
                                      style: context.text.labelSmall?.copyWith(
                                        color: c.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    hudCard,
                    const SizedBox(height: 10),
                    promptCard,
                    const SizedBox(height: 12),
                    arena,
                    const SizedBox(height: 12),
                    Center(
                      child: Column(
                        children: [
                          _DirBtn(
                            icon: Icons.keyboard_arrow_up_rounded,
                            color: biome.border,
                            onTap: () => _setDirection(_Dir.up),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _DirBtn(
                                icon: Icons.keyboard_arrow_left_rounded,
                                color: biome.border,
                                onTap: () => _setDirection(_Dir.left),
                              ),
                              const SizedBox(width: 58),
                              _DirBtn(
                                icon: Icons.keyboard_arrow_right_rounded,
                                color: biome.border,
                                onTap: () => _setDirection(_Dir.right),
                              ),
                            ],
                          ),
                          _DirBtn(
                            icon: Icons.keyboard_arrow_down_rounded,
                            color: biome.border,
                            onTap: () => _setDirection(_Dir.down),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SnakeBoardPainter extends CustomPainter {
  final int gridSize;
  final List<Point<int>> prevSnake;
  final List<Point<int>> snake;
  final _Dir dir;
  final List<_FoodCell> foods;
  final double t;
  final double tonguePhase;
  final _SnakeBiome biome;
  final int level;

  const _SnakeBoardPainter({
    required this.gridSize,
    required this.prevSnake,
    required this.snake,
    required this.dir,
    required this.foods,
    required this.t,
    required this.tonguePhase,
    required this.biome,
    required this.level,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / gridSize;
    final cellH = size.height / gridSize;
    final cell = min(cellW, cellH);

    // 1. Sol damier doux + décor selon le biome
    final paintA = Paint()..color = biome.bgA;
    final paintB = Paint()..color = biome.bgB;
    for (int y = 0; y < gridSize; y++) {
      for (int x = 0; x < gridSize; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * cellW, y * cellH, cellW + 0.5, cellH + 0.5),
          (x + y).isEven ? paintA : paintB,
        );
      }
    }
    _paintDecor(canvas, size);

    // 2. Orbes / fruits de réponses
    final pulse = 1.0 + 0.045 * sin(tonguePhase * pi * 2);
    for (final f in foods) {
      final center = Offset((f.pos.x + 0.5) * cellW, (f.pos.y + 0.5) * cellH);
      final r = cell * 0.44 * pulse;

      // Halo & ombre douce
      canvas.drawCircle(
        center.translate(0, 2.5),
        r,
        Paint()..color = Colors.black.withValues(alpha: biome.isDarkDecor ? 0.38 : 0.16),
      );
      canvas.drawCircle(
        center,
        r + 2.2,
        Paint()..color = biome.decorAccent.withValues(alpha: 0.25),
      );
      canvas.drawCircle(center, r, Paint()..color = biome.orbBg);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = biome.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      // Reflet glossy
      canvas.drawCircle(
        center.translate(-r * 0.28, -r * 0.28),
        r * 0.20,
        Paint()..color = Colors.white.withValues(alpha: biome.isDarkDecor ? 0.18 : 0.65),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: f.label,
          style: TextStyle(
            fontSize: cell * (f.label.length >= 4 ? 0.28 : 0.36),
            fontWeight: FontWeight.w900,
            color: biome.orbText,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }

    if (snake.isEmpty) return;

    // 3. Interpolation fluide 60 FPS de chaque segment
    final centers = <Offset>[];
    for (int i = 0; i < snake.length; i++) {
      final cur = snake[i];
      final prev = i < prevSnake.length ? prevSnake[i] : cur;
      double ix = cur.x.toDouble();
      double iy = cur.y.toDouble();
      // Évite le saut visuel en cas de téléportation bord-à-bord (wrap)
      if ((cur.x - prev.x).abs() <= 1 && (cur.y - prev.y).abs() <= 1) {
        ix = prev.x + (cur.x - prev.x) * t;
        iy = prev.y + (cur.y - prev.y) * t;
      }
      centers.add(Offset((ix + 0.5) * cellW, (iy + 0.5) * cellH));
    }

    // 4. Ombre portée sous le serpent
    for (int i = centers.length - 1; i >= 0; i--) {
      final frac = i / max(1, centers.length - 1);
      final r = cell * (0.44 - frac * 0.17);
      canvas.drawCircle(
        centers[i].translate(0, 3.0),
        r,
        Paint()..color = Colors.black.withValues(alpha: biome.isDarkDecor ? 0.35 : 0.18),
      );
    }

    // 5. Segments reliés (corps organique lisse avec dégradé & écailles)
    for (int i = centers.length - 1; i >= 1; i--) {
      final frac = i / max(1, centers.length - 1);
      final color = Color.lerp(biome.snakeBody, biome.snakeTail, frac)!;
      final r = cell * (0.43 - frac * 0.17);
      final pCur = centers[i];
      final pNext = centers[i - 1];
      if ((pCur - pNext).distance < cell * 1.6) {
        canvas.drawLine(
          pCur,
          pNext,
          Paint()
            ..color = color
            ..strokeWidth = r * 1.95
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawCircle(pCur, r, Paint()..color = color);
      // Motifs dorsaux / écailles subtiles
      if (i.isEven) {
        canvas.drawCircle(
          pCur,
          r * 0.44,
          Paint()..color = biome.snakeBelly.withValues(alpha: 0.48),
        );
      }
    }

    // 6. Tête expressive avec langue fourchue animée + yeux + narines
    final head = centers.first;
    final headR = cell * 0.47;
    final angle = switch (dir) {
      _Dir.right => 0.0,
      _Dir.down => pi / 2,
      _Dir.left => pi,
      _Dir.up => -pi / 2,
    };

    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(angle);

    // Langue fourchue animée
    final tongueOut = (sin(tonguePhase * pi * 2) > 0.15)
        ? (0.5 + 0.5 * sin(tonguePhase * pi * 6))
        : 0.0;
    if (tongueOut > 0.05) {
      final tl = headR * (0.45 + 0.48 * tongueOut);
      final tonguePaint = Paint()
        ..color = const Color(0xFFEF4444)
        ..strokeWidth = max(1.8, cell * 0.075)
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(Offset(headR * 0.72, 0), Offset(headR * 0.72 + tl, 0), tonguePaint);
      canvas.drawLine(
        Offset(headR * 0.72 + tl, 0),
        Offset(headR * 0.72 + tl + headR * 0.25, -headR * 0.22),
        tonguePaint,
      );
      canvas.drawLine(
        Offset(headR * 0.72 + tl, 0),
        Offset(headR * 0.72 + tl + headR * 0.25, headR * 0.22),
        tonguePaint,
      );
    }

    // Forme ovale de la tête
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: headR * 2.15, height: headR * 1.92),
      Paint()..color = biome.snakeHead,
    );
    // Reflet frontal
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-headR * 0.18, 0),
        width: headR * 0.9,
        height: headR * 0.9,
      ),
      Paint()..color = biome.snakeBelly.withValues(alpha: 0.30),
    );
    // Yeux blancs + pupilles + brillance
    for (final sign in const [-1.0, 1.0]) {
      final eyeC = Offset(headR * 0.28, sign * headR * 0.46);
      canvas.drawCircle(eyeC, headR * 0.28, Paint()..color = Colors.white);
      canvas.drawCircle(
        eyeC.translate(headR * 0.08, 0),
        headR * 0.15,
        Paint()..color = const Color(0xFF0F172A),
      );
      canvas.drawCircle(
        eyeC.translate(headR * 0.11, -headR * 0.06),
        headR * 0.06,
        Paint()..color = Colors.white,
      );
    }
    // Narines
    final nostril = Paint()..color = Colors.black.withValues(alpha: 0.45);
    canvas.drawCircle(Offset(headR * 0.80, -headR * 0.18), headR * 0.07, nostril);
    canvas.drawCircle(Offset(headR * 0.80, headR * 0.18), headR * 0.07, nostril);

    canvas.restore();
  }

  void _paintDecor(Canvas canvas, Size size) {
    final p = Paint()
      ..color = biome.decorAccent.withValues(alpha: biome.isDarkDecor ? 0.24 : 0.12);
    final rng = Random(level * 97);
    if (biome.isDarkDecor) {
      // Étoiles / lucioles scintillantes
      for (int i = 0; i < 24; i++) {
        canvas.drawCircle(
          Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
          1.2 + rng.nextDouble() * 2.2,
          p,
        );
      }
    } else {
      // Motifs organiques (petits galets / feuilles / bulles)
      for (int i = 0; i < 14; i++) {
        canvas.drawCircle(
          Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
          4 + rng.nextDouble() * 10,
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnakeBoardPainter old) => true;
}

class _HudStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _HudStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.text.labelSmall?.copyWith(color: c.textSecondary, fontSize: 10.5),
        ),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
            color: color,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

class _DirBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _DirBtn({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Material(
        color: c.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.4)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            width: 54,
            height: 46,
            child: Icon(icon, size: 28, color: color),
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
      color: Colors.black.withValues(alpha: 0.58),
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
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.90),
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
