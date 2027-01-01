import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

class _BlitzQ {
  final String prompt;
  final List<String> options;
  final int correctIdx;

  const _BlitzQ({
    required this.prompt,
    required this.options,
    required this.correctIdx,
  });
}

/// Jeu **Reflex Calcul / Speed Blitz** : 45 secondes ultra-rythmées avec
/// séries de combos, 4 grosses cartes colorées et bonus de temps à chaque bonne réponse.
class QuickMathBlitzPage extends StatefulWidget {
  final EduGameDefinition game;
  final Map<String, dynamic> bundle;

  const QuickMathBlitzPage({
    super.key,
    required this.game,
    required this.bundle,
  });

  @override
  State<QuickMathBlitzPage> createState() => _QuickMathBlitzPageState();
}

class _QuickMathBlitzPageState extends State<QuickMathBlitzPage> {
  static const int _totalSec = 45;
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  Timer? _timer;
  int _secondsLeft = _totalSec;
  int _score = 0;
  int _combo = 0;
  int _correct = 0;
  int _pointsEarned = 0;
  bool _gameOver = false;
  int? _pickedIdx;
  bool _locked = false;
  DateTime _startedAt = DateTime.now();
  _BlitzQ _current = const _BlitzQ(prompt: '2 + 2 = ?', options: ['3', '4', '5', '6'], correctIdx: 1);

  String get _mode => (widget.bundle['mode'] ?? 'arithmetic').toString();

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _gameOver) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.digit1 || k == LogicalKeyboardKey.numpad1) {
      _pick(0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.digit2 || k == LogicalKeyboardKey.numpad2) {
      _pick(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.digit3 || k == LogicalKeyboardKey.numpad3) {
      _pick(2);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.digit4 || k == LogicalKeyboardKey.numpad4) {
      _pick(3);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _start() {
    _timer?.cancel();
    _secondsLeft = _totalSec;
    _score = 0;
    _combo = 0;
    _correct = 0;
    _pointsEarned = 0;
    _gameOver = false;
    _pickedIdx = null;
    _locked = false;
    _startedAt = DateTime.now();
    _current = _nextQuestion();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _gameOver) return;
      setState(() {
        _secondsLeft--;
        if (_secondsLeft <= 0) {
          _end();
        }
      });
    });
    setState(() {});
  }

  _BlitzQ _nextQuestion() {
    final custom = widget.bundle['questions'];
    if (custom is List && custom.isNotEmpty) {
      final raw = custom[_rng.nextInt(custom.length)];
      if (raw is Map && raw['options'] is List) {
        final opts = (raw['options'] as List).map((e) => e.toString()).toList();
        final ans = (raw['answer'] ?? opts.first).toString();
        opts.shuffle(_rng);
        return _BlitzQ(
          prompt: (raw['prompt'] ?? '?').toString(),
          options: opts,
          correctIdx: max(0, opts.indexOf(ans)),
        );
      }
    }

    String prompt;
    String answer;
    final distractors = <String>{};

    switch (_mode) {
      case 'college':
        final pick = _rng.nextInt(3);
        if (pick == 0) {
          final a = 2 + _rng.nextInt(10);
          final b = 2 + _rng.nextInt(6);
          final c = 2 + _rng.nextInt(6);
          final ans = a + b * c;
          prompt = '$a + $b × $c = ?';
          answer = '$ans';
          distractors.addAll(['${(a + b) * c}', '${ans + 2}', '${max(1, ans - 3)}']);
        } else if (pick == 1) {
          final n = 5 + _rng.nextInt(11);
          final ans = n * n;
          prompt = '$n² = ?';
          answer = '$ans';
          distractors.addAll(['${n * 2}', '${ans + n}', '${max(1, ans - 10)}']);
        } else {
          final pct = [10, 20, 25, 50][_rng.nextInt(4)];
          final base = (2 + _rng.nextInt(9)) * 20;
          final ans = base * pct ~/ 100;
          prompt = '$pct% de $base = ?';
          answer = '$ans';
          distractors.addAll(['${ans + 10}', '${max(2, ans - 5)}', '${ans * 2}']);
        }
      case 'binary':
        final n = 2 + _rng.nextInt(30);
        prompt = '${n.toRadixString(2)}₂ = ?₁₀';
        answer = '$n';
        distractors.addAll(['${n + 1}', '${max(1, n - 2)}', '${n + 4}']);
      default:
        final a = 2 + _rng.nextInt(12);
        final b = 2 + _rng.nextInt(12);
        final op = _rng.nextInt(3);
        if (op == 0) {
          final ans = a * b;
          prompt = '$a × $b = ?';
          answer = '$ans';
          distractors.addAll(['${ans + a}', '${max(1, ans - b)}', '${ans + 2}']);
        } else if (op == 1) {
          final ans = a + b;
          prompt = '$a + $b = ?';
          answer = '$ans';
          distractors.addAll(['${ans + 1}', '${max(1, ans - 2)}', '${ans + 3}']);
        } else {
          final big = max(a, b) + 5;
          final small = min(a, b);
          final ans = big - small;
          prompt = '$big − $small = ?';
          answer = '$ans';
          distractors.addAll(['${ans + 1}', '${max(0, ans - 1)}', '${ans + 2}']);
        }
    }

    distractors.remove(answer);
    final opts = [answer, ...distractors.take(3)];
    while (opts.length < 4) {
      opts.add('${int.tryParse(answer) ?? 0 + opts.length + 3}');
    }
    opts.shuffle(_rng);
    return _BlitzQ(prompt: prompt, options: opts, correctIdx: opts.indexOf(answer));
  }

  void _pick(int idx) {
    if (_locked || _gameOver) return;
    _locked = true;
    _pickedIdx = idx;
    final ok = idx == _current.correctIdx;

    if (ok) {
      _combo++;
      _correct++;
      _score += 12 + min(28, (_combo - 1) * 4);
      if (_combo % 5 == 0) _secondsLeft = min(_totalSec, _secondsLeft + 3);
      ChatSoundService.instance.playCorrect();
    } else {
      _combo = 0;
      _secondsLeft = max(0, _secondsLeft - 2);
      ChatSoundService.instance.playWrong();
    }
    setState(() {});

    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted || _gameOver) return;
      if (_secondsLeft <= 0) {
        _end();
        return;
      }
      setState(() {
        _pickedIdx = null;
        _locked = false;
        _current = _nextQuestion();
      });
    });
  }

  void _end() {
    _timer?.cancel();
    _gameOver = true;
    _pointsEarned = max(_correct > 0 ? widget.game.basePoints : 0, _score ~/ 10);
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
        won: _correct >= 5,
        playedAt: DateTime.now().toUtc(),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lang = Localizations.localeOf(context).languageCode;
    final accent = widget.game.color;
    final ratio = (_secondsLeft / _totalSec).clamp(0.0, 1.0);
    const tileColors = [
      Color(0xFF3B82F6),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFFF59E0B),
    ];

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
              tooltip: context.t('games.restart'),
              onPressed: _start,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, viewport) {
            final isWide = viewport.maxWidth >= 860;

            final hudCard = Container(
              padding: const EdgeInsets.all(14),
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
                      Text(
                        '${context.t('games.score')}: $_score',
                        style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: accent),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: c.warning.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '×${max(1, _combo)}',
                          style: TextStyle(fontWeight: FontWeight.w900, color: c.warning),
                        ),
                      ),
                      Text(
                        '${_secondsLeft}s',
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: _secondsLeft <= 10 ? c.error : c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      color: _secondsLeft <= 10 ? c.error : accent,
                      backgroundColor: c.subtleSurface,
                    ),
                  ),
                ],
              ),
            );

            final gameOverCard = Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: c.cardSurface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt_rounded, size: 52, color: accent),
                  const SizedBox(height: 8),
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
                    onPressed: _start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(context.t('games.play_again')),
                  ),
                ],
              ),
            );

            final playArea = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: isWide ? 42 : 34),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accent, Color.lerp(accent, Colors.black, 0.16)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.30),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Text(
                    _current.prompt,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isWide ? 36 : 30,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: isWide ? 2.1 : 1.55,
                  ),
                  itemCount: 4,
                  itemBuilder: (_, idx) {
                    final baseColor = tileColors[idx % tileColors.length];
                    Color bg = baseColor;
                    if (_pickedIdx != null) {
                      if (idx == _current.correctIdx) {
                        bg = const Color(0xFF10B981);
                      } else if (idx == _pickedIdx) {
                        bg = const Color(0xFFEF4444);
                      } else {
                        bg = baseColor.withValues(alpha: 0.45);
                      }
                    }
                    return Material(
                      color: bg,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _pick(idx),
                        child: Stack(
                          children: [
                            if (isWide)
                              Positioned(
                                left: 10,
                                top: 8,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.24),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${idx + 1}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _current.options[idx],
                                    style: TextStyle(
                                      fontSize: isWide ? 28 : 24,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            );

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: _gameOver ? gameOverCard : playArea),
                        const SizedBox(width: 28),
                        SizedBox(
                          width: 280,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              hudCard,
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                ),
                                onPressed: _start,
                                icon: const Icon(Icons.refresh_rounded, size: 19),
                                label: Text(context.t('games.restart')),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                                        '1 · 2 · 3 · 4',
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
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    hudCard,
                    const SizedBox(height: 22),
                    _gameOver ? gameOverCard : playArea,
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
