import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

/// Jeu 2048 Éducatif : lit ses étiquettes de tuiles (`2, 4, 8...`, unités SI,
/// puissances de 2, binaire/hexa, chimie...) depuis le `bundle.json` téléchargé.
class Edu2048GamePage extends StatefulWidget {
  final EduGameDefinition game;
  final Map<String, dynamic> bundle;

  const Edu2048GamePage({
    super.key,
    required this.game,
    required this.bundle,
  });

  @override
  State<Edu2048GamePage> createState() => _Edu2048GamePageState();
}

class _Edu2048GamePageState extends State<Edu2048GamePage> {
  static const int _n = 4;
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  late List<List<int>> _grid;
  int _score = 0;
  int _maxExponent = 1;
  bool _gameOver = false;
  bool _sessionSaved = false;
  DateTime _startedAt = DateTime.now();
  Offset? _dragStart;
  bool _dragHandled = false;

  /// Map exponent (1 -> 2, 2 -> 4, ..., 11 -> 2048) -> étiquette affichée.
  late final List<String> _tileLabels;

  @override
  void initState() {
    super.initState();
    final rawLabels = widget.bundle['tile_labels'];
    if (rawLabels is List && rawLabels.isNotEmpty) {
      _tileLabels = rawLabels.map((e) => e.toString()).toList();
    } else {
      _tileLabels = List.generate(13, (i) => '${1 << (i + 1)}');
    }
    _resetGame();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _resetGame() {
    _grid = List.generate(_n, (_) => List.filled(_n, 0));
    _score = 0;
    _maxExponent = 1;
    _gameOver = false;
    _sessionSaved = false;
    _startedAt = DateTime.now();
    _spawnTile();
    _spawnTile();
    setState(() {});
  }

  String _labelFor(int exp) {
    if (exp <= 0) return '';
    final idx = exp - 1;
    if (idx >= 0 && idx < _tileLabels.length) return _tileLabels[idx];
    return '${1 << exp}';
  }

  void _spawnTile() {
    final empties = <(int, int)>[];
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if (_grid[r][c] == 0) empties.add((r, c));
      }
    }
    if (empties.isEmpty) return;
    final (r, c) = empties[_rng.nextInt(empties.length)];
    _grid[r][c] = _rng.nextDouble() < 0.85 ? 1 : 2;
  }

  (List<int>, int, bool) _slideLine(List<int> line) {
    final nonZero = line.where((v) => v != 0).toList();
    final merged = <int>[];
    int gained = 0;
    int i = 0;
    while (i < nonZero.length) {
      if (i + 1 < nonZero.length && nonZero[i] == nonZero[i + 1]) {
        final nextExp = nonZero[i] + 1;
        merged.add(nextExp);
        gained += 1 << nextExp;
        if (nextExp > _maxExponent) _maxExponent = nextExp;
        i += 2;
      } else {
        merged.add(nonZero[i]);
        i += 1;
      }
    }
    while (merged.length < _n) {
      merged.add(0);
    }
    bool changed = false;
    for (int k = 0; k < _n; k++) {
      if (merged[k] != line[k]) {
        changed = true;
        break;
      }
    }
    return (merged, gained, changed);
  }

  void _move(int dx, int dy) {
    if (_gameOver) return;
    bool anyChanged = false;
    int totalGained = 0;

    if (dx != 0) {
      for (int r = 0; r < _n; r++) {
        final row = dx > 0 ? _grid[r].reversed.toList() : List<int>.from(_grid[r]);
        final (next, gained, changed) = _slideLine(row);
        if (changed) anyChanged = true;
        totalGained += gained;
        _grid[r] = dx > 0 ? next.reversed.toList() : next;
      }
    } else if (dy != 0) {
      for (int c = 0; c < _n; c++) {
        final col = [for (int r = 0; r < _n; r++) _grid[r][c]];
        final oriented = dy > 0 ? col.reversed.toList() : col;
        final (next, gained, changed) = _slideLine(oriented);
        if (changed) anyChanged = true;
        totalGained += gained;
        final placed = dy > 0 ? next.reversed.toList() : next;
        for (int r = 0; r < _n; r++) {
          _grid[r][c] = placed[r];
        }
      }
    }

    if (!anyChanged) return;

    _score += totalGained;
    _spawnTile();
    if (totalGained > 0) {
      ChatSoundService.instance.playTap();
    }
    if (!_hasMovesLeft()) {
      _gameOver = true;
      _saveSession();
    }
    setState(() {});
  }

  bool _hasMovesLeft() {
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if (_grid[r][c] == 0) return true;
        if (c + 1 < _n && _grid[r][c] == _grid[r][c + 1]) return true;
        if (r + 1 < _n && _grid[r][c] == _grid[r + 1][c]) return true;
      }
    }
    return false;
  }

  void _saveSession() {
    if (_sessionSaved) return;
    _sessionSaved = true;
    final duration = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 7200);
    // Aucun plafond journalier : points réels proportionnels au score et à la tuile max.
    final points = max(
      widget.game.basePoints,
      (_score ~/ 35) + (_maxExponent * 4),
    );
    ChatSoundService.instance.playSuccess();
    EduGamesService.instance.recordSession(
      EduGameSessionResult(
        gameId: widget.game.id,
        engine: widget.game.engine,
        levelRank: widget.game.minLevelRank,
        score: _score,
        pointsEarned: points,
        durationSeconds: duration,
        won: _maxExponent >= 9,
        playedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Color _tileColor(int exp, bool isDark) {
    if (exp == 0) {
      return isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    }
    const palette = [
      Color(0xFF60A5FA),
      Color(0xFF3B82F6),
      Color(0xFF6366F1),
      Color(0xFF8B5CF6),
      Color(0xFFA855F7),
      Color(0xFFEC4899),
      Color(0xFFF43F5E),
      Color(0xFFF97316),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFF14B8A6),
    ];
    return palette[(exp - 1) % palette.length];
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA) {
      _move(-1, 0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) {
      _move(1, 0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW) {
      _move(0, -1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS) {
      _move(0, 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final best = max(EduGamesService.instance.statsFor(widget.game.id).bestScore, _score);
    final earned = max(widget.game.basePoints, (_score ~/ 35) + (_maxExponent * 4));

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
              onPressed: _resetGame,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ScoreBox(
                        label: context.t('games.score'),
                        value: '$_score',
                        accent: widget.game.color,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ScoreBox(
                        label: context.t('games.best'),
                        value: '$best',
                        accent: c.success,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  context.t('games.g2048_hint'),
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 12),
                // Grille 4×4 interactive
                AspectRatio(
                  aspectRatio: 1,
                  child: GestureDetector(
                    onPanStart: (d) {
                      _dragStart = d.localPosition;
                      _dragHandled = false;
                    },
                    onPanUpdate: (d) {
                      if (_dragHandled || _dragStart == null) return;
                      final delta = d.localPosition - _dragStart!;
                      if (delta.distance < 24) return;
                      _dragHandled = true;
                      if (delta.dx.abs() > delta.dy.abs()) {
                        _move(delta.dx > 0 ? 1 : -1, 0);
                      } else {
                        _move(0, delta.dy > 0 ? 1 : -1);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Stack(
                        children: [
                          GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: _n,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                            ),
                            itemCount: _n * _n,
                            itemBuilder: (_, idx) {
                              final r = idx ~/ _n;
                              final col = idx % _n;
                              final exp = _grid[r][col];
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: _tileColor(exp, isDark),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: exp == 0
                                    ? null
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _labelFor(exp),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                              );
                            },
                          ),
                          if (_gameOver)
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    context.t('games.game_over'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    context.t('games.points_earned', {
                                      'score': '$_score',
                                      'points': '$earned',
                                    }),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.9),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: _resetGame,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: Text(context.t('games.play_again')),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Légende de progression des tuiles
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: List.generate(
                    min(8, _tileLabels.length),
                    (i) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.cardSurface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        _tileLabels[i],
                        style: context.text.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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

class _ScoreBox extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  const _ScoreBox({required this.label, required this.value, required this.accent});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          Text(label, style: context.text.labelSmall?.copyWith(color: c.textSecondary)),
          const SizedBox(height: 2),
          Text(
            value,
            style: context.text.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
