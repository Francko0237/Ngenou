import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

class _Tile {
  final int id;
  final int row;
  final int col;
  final int exp;
  final bool isNew;
  final bool isMerged;

  const _Tile({
    required this.id,
    required this.row,
    required this.col,
    required this.exp,
    this.isNew = false,
    this.isMerged = false,
  });

  _Tile copyWith({int? row, int? col, int? exp, bool? isNew, bool? isMerged}) =>
      _Tile(
        id: id,
        row: row ?? this.row,
        col: col ?? this.col,
        exp: exp ?? this.exp,
        isNew: isNew ?? this.isNew,
        isMerged: isMerged ?? this.isMerged,
      );
}

/// Jeu 2048 Éducatif ultra-fluide : glissement animé (`AnimatedPositioned`),
/// rebond de fusion, apparition douce, annulation du dernier coup (Undo) et
/// étiquettes dynamiques lues depuis le `bundle.json` téléchargé.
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

  int _nextId = 1;
  List<_Tile> _tiles = [];
  List<_Tile>? _undoTiles;
  int _undoScore = 0;
  int _score = 0;
  int _lastGain = 0;
  int _gainKey = 0;
  int _maxExponent = 1;
  bool _gameOver = false;
  bool _sessionSaved = false;
  DateTime _startedAt = DateTime.now();
  Offset? _dragStart;
  bool _dragHandled = false;
  Timer? _gainTimer;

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
    _gainTimer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetGame() {
    _tiles = [];
    _undoTiles = null;
    _score = 0;
    _lastGain = 0;
    _maxExponent = 1;
    _gameOver = false;
    _sessionSaved = false;
    _startedAt = DateTime.now();
    _spawnTile();
    _spawnTile();
    setState(() {});
  }

  void _undo() {
    if (_undoTiles == null || _gameOver) return;
    setState(() {
      _tiles = _undoTiles!.map((t) => t.copyWith(isNew: false, isMerged: false)).toList();
      _score = _undoScore;
      _undoTiles = null;
      _maxExponent = _tiles.fold(1, (m, t) => max(m, t.exp));
    });
    ChatSoundService.instance.playTap();
  }

  String _labelFor(int exp) {
    if (exp <= 0) return '';
    final idx = exp - 1;
    if (idx >= 0 && idx < _tileLabels.length) return _tileLabels[idx];
    return '${1 << exp}';
  }

  void _spawnTile() {
    final used = _tiles.map((t) => (t.row, t.col)).toSet();
    final empties = <(int, int)>[];
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if (!used.contains((r, c))) empties.add((r, c));
      }
    }
    if (empties.isEmpty) return;
    final (r, c) = empties[_rng.nextInt(empties.length)];
    _tiles.add(
      _Tile(
        id: _nextId++,
        row: r,
        col: c,
        exp: _rng.nextDouble() < 0.85 ? 1 : 2,
        isNew: true,
      ),
    );
  }

  void _move(int dx, int dy) {
    if (_gameOver) return;
    final snapshot = _tiles.map((t) => t.copyWith(isNew: false, isMerged: false)).toList();
    final snapshotScore = _score;

    // Construit une grille de références vers les tuiles existantes
    final grid = List.generate(_n, (_) => List<_Tile?>.filled(_n, null));
    for (final t in snapshot) {
      grid[t.row][t.col] = t;
    }

    final nextTiles = <_Tile>[];
    bool changed = false;
    int gained = 0;

    // Parcours ligne par ligne / colonne par colonne dans le sens du mouvement
    for (int lineIdx = 0; lineIdx < _n; lineIdx++) {
      final line = <_Tile>[];
      for (int k = 0; k < _n; k++) {
        final step = (dx > 0 || dy > 0) ? (_n - 1 - k) : k;
        final r = dx != 0 ? lineIdx : step;
        final c = dx != 0 ? step : lineIdx;
        final tile = grid[r][c];
        if (tile != null) line.add(tile);
      }

      int targetSlot = 0;
      int i = 0;
      while (i < line.length) {
        final destStep = (dx > 0 || dy > 0) ? (_n - 1 - targetSlot) : targetSlot;
        final destR = dx != 0 ? lineIdx : destStep;
        final destC = dx != 0 ? destStep : lineIdx;

        final a = line[i];
        if (i + 1 < line.length && line[i + 1].exp == a.exp) {
          final b = line[i + 1];
          final nextExp = a.exp + 1;
          // Garde l'id de `a` pour un glissement fluide vers la fusion
          nextTiles.add(
            a.copyWith(
              row: destR,
              col: destC,
              exp: nextExp,
              isNew: false,
              isMerged: true,
            ),
          );
          if (a.row != destR || a.col != destC || b.row != destR || b.col != destC) {
            changed = true;
          }
          gained += 1 << nextExp;
          if (nextExp > _maxExponent) _maxExponent = nextExp;
          i += 2;
        } else {
          nextTiles.add(
            a.copyWith(
              row: destR,
              col: destC,
              isNew: false,
              isMerged: false,
            ),
          );
          if (a.row != destR || a.col != destC) changed = true;
          i += 1;
        }
        targetSlot++;
      }
    }

    if (!changed) return;

    _undoTiles = snapshot;
    _undoScore = snapshotScore;
    _tiles = nextTiles;
    _score += gained;
    if (gained > 0) {
      _lastGain = gained;
      _gainKey++;
      _gainTimer?.cancel();
      _gainTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) setState(() => _lastGain = 0);
      });
      ChatSoundService.instance.playTap();
    }
    _spawnTile();
    if (!_hasMovesLeft()) {
      _gameOver = true;
      _saveSession();
    }
    setState(() {});
  }

  bool _hasMovesLeft() {
    if (_tiles.length < _n * _n) return true;
    final grid = List.generate(_n, (_) => List<int>.filled(_n, 0));
    for (final t in _tiles) {
      grid[t.row][t.col] = t.exp;
    }
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if (c + 1 < _n && grid[r][c] == grid[r][c + 1]) return true;
        if (r + 1 < _n && grid[r][c] == grid[r + 1][c]) return true;
      }
    }
    return false;
  }

  void _saveSession() {
    if (_sessionSaved) return;
    _sessionSaved = true;
    final duration = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 7200);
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

  Color _tileColor(int exp) {
    const palette = [
      Color(0xFF38BDF8), // 2
      Color(0xFF3B82F6), // 4
      Color(0xFF6366F1), // 8
      Color(0xFF8B5CF6), // 16
      Color(0xFFA855F7), // 32
      Color(0xFFEC4899), // 64
      Color(0xFFF43F5E), // 128
      Color(0xFFF97316), // 256
      Color(0xFFF59E0B), // 512
      Color(0xFF10B981), // 1024
      Color(0xFF0F766E), // 2048
    ];
    return palette[(exp - 1).clamp(0, palette.length - 1) % palette.length];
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
    if (k == LogicalKeyboardKey.keyZ) {
      _undo();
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
              tooltip: context.t('games.undo'),
              onPressed: _undoTiles == null || _gameOver ? null : _undo,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: context.t('games.restart'),
              onPressed: _resetGame,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, viewport) {
            final isWide = viewport.maxWidth >= 860;

            final scoresRow = Row(
              children: [
                Expanded(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _ScoreBox(
                        label: context.t('games.score'),
                        value: '$_score',
                        accent: widget.game.color,
                      ),
                      if (_lastGain > 0)
                        Positioned(
                          right: 12,
                          top: -8,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey(_gainKey),
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 520),
                            builder: (_, v, child) => Opacity(
                              opacity: 1.0 - v,
                              child: Transform.translate(
                                offset: Offset(0, -18 * v),
                                child: child,
                              ),
                            ),
                            child: Text(
                              '+$_lastGain',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: c.success,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                    ],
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
            );

            final legendWrap = Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
              children: List.generate(
                min(10, _tileLabels.length),
                (i) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: i + 1 <= _maxExponent
                        ? _tileColor(i + 1).withValues(alpha: 0.18)
                        : c.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: i + 1 <= _maxExponent
                          ? _tileColor(i + 1)
                          : c.border,
                    ),
                  ),
                  child: Text(
                    _tileLabels[i],
                    style: context.text.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: i + 1 <= _maxExponent
                          ? _tileColor(i + 1)
                          : c.textSecondary,
                    ),
                  ),
                ),
              ),
            );

            final board = AspectRatio(
              aspectRatio: 1,
              child: GestureDetector(
                onPanStart: (d) {
                  _dragStart = d.localPosition;
                  _dragHandled = false;
                },
                onPanUpdate: (d) {
                  if (_dragHandled || _dragStart == null) return;
                  final delta = d.localPosition - _dragStart!;
                  if (delta.distance < 18) return;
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
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 8.0;
                      final tileW = (constraints.maxWidth - gap * (_n - 1)) / _n;
                      final tileH = (constraints.maxHeight - gap * (_n - 1)) / _n;

                      return Stack(
                        children: [
                          for (int r = 0; r < _n; r++)
                            for (int col = 0; col < _n; col++)
                              Positioned(
                                left: col * (tileW + gap),
                                top: r * (tileH + gap),
                                width: tileW,
                                height: tileH,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                              ),
                          ..._tiles.map((tile) {
                            final tileColor = _tileColor(tile.exp);
                            return AnimatedPositioned(
                              key: ValueKey('tile_${tile.id}'),
                              duration: const Duration(milliseconds: 145),
                              curve: Curves.easeOutCubic,
                              left: tile.col * (tileW + gap),
                              top: tile.row * (tileH + gap),
                              width: tileW,
                              height: tileH,
                              child: _AnimatedTileFace(
                                key: ValueKey('face_${tile.id}_${tile.exp}'),
                                label: _labelFor(tile.exp),
                                color: tileColor,
                                isNew: tile.isNew,
                                isMerged: tile.isMerged,
                              ),
                            );
                          }),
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
                      );
                    },
                  ),
                ),
              ),
            );

            if (isWide) {
              final boardSize = min(
                viewport.maxHeight - 48.0,
                min(viewport.maxWidth - 360.0, 580.0),
              ).clamp(360.0, 580.0);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(width: boardSize, height: boardSize, child: board),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 290,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            scoresRow,
                            const SizedBox(height: 14),
                            Text(
                              context.t('games.g2048_hint'),
                              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
                            ),
                            const SizedBox(height: 14),
                            legendWrap,
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                    ),
                                    onPressed: _undoTiles == null || _gameOver ? null : _undo,
                                    icon: const Icon(Icons.undo_rounded, size: 18),
                                    label: Text(context.t('games.undo')),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: widget.game.color,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                    ),
                                    onPressed: _resetGame,
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: Text(context.t('games.restart')),
                                  ),
                                ),
                              ],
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
                                      '↑ ↓ ← → / WASD · Z = Undo',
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
                constraints: const BoxConstraints(maxWidth: 480),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    scoresRow,
                    const SizedBox(height: 12),
                    Text(
                      context.t('games.g2048_hint'),
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    board,
                    const SizedBox(height: 14),
                    legendWrap,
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

class _AnimatedTileFace extends StatelessWidget {
  final String label;
  final Color color;
  final bool isNew;
  final bool isMerged;

  const _AnimatedTileFace({
    super.key,
    required this.label,
    required this.color,
    required this.isNew,
    required this.isMerged,
  });

  @override
  Widget build(BuildContext context) {
    final child = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, Color.lerp(color, Colors.black, 0.12)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );

    if (isNew) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.25, end: 1.0),
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutBack,
        builder: (_, scale, c) => Transform.scale(scale: scale, child: c),
        child: child,
      );
    }
    if (isMerged) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 200),
        builder: (_, t, c) {
          final bump = 1.0 + 0.16 * sin(t * pi);
          return Transform.scale(scale: bump, child: c);
        },
        child: child,
      );
    }
    return child;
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
      width: double.infinity,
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
