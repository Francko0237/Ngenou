import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/edu_game.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/services/edu_games_service.dart';

enum _LetterState { empty, absent, present, correct }

/// Jeu Mot du jour (Wordle éducatif clair et intuitif) :
/// - Légende couleur immédiate (Vert / Orange / Gris)
/// - Indice texte + bouton « Révéler 1 lettre » (1 fois par mot)
/// - Clavier automatique AZERTY (FR) / QWERTY (autres langues)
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
  static const int _maxAttempts = 6;
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  bool _initialized = false;
  String _target = 'COURS';
  String _hint = '';
  final List<String> _guesses = [];
  String _current = '';
  bool _finished = false;
  bool _won = false;
  int _pointsEarned = 0;
  int? _revealedIndex;
  DateTime _startedAt = DateTime.now();

  List<Map<String, String>> _wordBank(String lang) {
    final wordsByLang = widget.bundle['words_by_lang'];
    dynamic rawList;
    if (wordsByLang is Map) {
      rawList = wordsByLang[lang] ?? wordsByLang['fr'] ?? wordsByLang['en'];
    }
    rawList ??= widget.bundle['words'];
    final out = <Map<String, String>>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map && item['word'] != null) {
          final w = _normalize(item['word'].toString());
          if (w.length >= 4 && w.length <= 7) {
            out.add({
              'word': w,
              'hint': (item['hint'] ?? '').toString(),
            });
          }
        } else if (item is String) {
          final w = _normalize(item);
          if (w.length >= 4 && w.length <= 7) {
            out.add({'word': w, 'hint': ''});
          }
        }
      }
    }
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
      _pickNewWord();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _pickNewWord() {
    final lang = Localizations.localeOf(context).languageCode;
    final bank = _wordBank(lang);
    if (bank.isEmpty) {
      _target = 'LIVRE';
      _hint = '';
    } else {
      final chosen = bank[_rng.nextInt(bank.length)];
      _target = chosen['word']!;
      _hint = chosen['hint'] ?? '';
    }
    _guesses.clear();
    _current = '';
    _finished = false;
    _won = false;
    _pointsEarned = 0;
    _revealedIndex = null;
    _startedAt = DateTime.now();
    setState(() {});
  }

  void _revealOneLetter() {
    if (_finished || _revealedIndex != null) return;
    final idx = _rng.nextInt(_target.length);
    ChatSoundService.instance.playFlip();
    setState(() => _revealedIndex = idx);
  }

  List<_LetterState> _evaluate(String guess) {
    final len = _target.length;
    final states = List<_LetterState>.filled(len, _LetterState.absent);
    final counts = <String, int>{};
    for (int i = 0; i < len; i++) {
      if (guess[i] == _target[i]) {
        states[i] = _LetterState.correct;
      } else {
        counts[_target[i]] = (counts[_target[i]] ?? 0) + 1;
      }
    }
    for (int i = 0; i < len; i++) {
      if (states[i] == _LetterState.correct) continue;
      final ch = guess[i];
      if ((counts[ch] ?? 0) > 0) {
        states[i] = _LetterState.present;
        counts[ch] = counts[ch]! - 1;
      }
    }
    return states;
  }

  Map<String, _LetterState> _keyboardStates() {
    final map = <String, _LetterState>{};
    for (final g in _guesses) {
      final eval = _evaluate(g);
      for (int i = 0; i < g.length; i++) {
        final ch = g[i];
        final prev = map[ch] ?? _LetterState.empty;
        final next = eval[i];
        if (next == _LetterState.correct ||
            (next == _LetterState.present && prev != _LetterState.correct) ||
            (next == _LetterState.absent && prev == _LetterState.empty)) {
          map[ch] = next;
        }
      }
    }
    return map;
  }

  void _onLetter(String ch) {
    if (_finished || _current.length >= _target.length) return;
    ChatSoundService.instance.playTap();
    setState(() => _current += ch);
  }

  void _onBackspace() {
    if (_finished || _current.isEmpty) return;
    setState(() => _current = _current.substring(0, _current.length - 1));
  }

  void _onSubmit() {
    if (_finished || _current.length != _target.length) return;
    final guess = _current;
    _guesses.add(guess);
    _current = '';

    if (guess == _target) {
      _finished = true;
      _won = true;
      final attemptsLeft = _maxAttempts - _guesses.length;
      final score = 100 + attemptsLeft * 35;
      _pointsEarned = max(5, widget.game.basePoints + attemptsLeft * 12 - (_revealedIndex != null ? 5 : 0));
      ChatSoundService.instance.playSuccess();
      _record(score: score, won: true);
    } else if (_guesses.length >= _maxAttempts) {
      _finished = true;
      _won = false;
      _pointsEarned = 5;
      ChatSoundService.instance.playWrong();
      _record(score: 10, won: false);
    } else {
      ChatSoundService.instance.playFlip();
    }
    setState(() {});
  }

  void _record({required int score, required bool won}) {
    final duration = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 7200);
    EduGamesService.instance.recordSession(
      EduGameSessionResult(
        gameId: widget.game.id,
        engine: widget.game.engine,
        levelRank: widget.game.minLevelRank,
        score: score,
        pointsEarned: _pointsEarned,
        durationSeconds: duration,
        won: won,
        playedAt: DateTime.now().toUtc(),
      ),
    );
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter) {
      _onSubmit();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _onBackspace();
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && RegExp(r'^[a-zA-Z]$').hasMatch(ch)) {
      _onLetter(ch.toUpperCase());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Color _bgFor(_LetterState s, AppColorTokens c, bool isDark) {
    switch (s) {
      case _LetterState.correct:
        return const Color(0xFF10B981);
      case _LetterState.present:
        return const Color(0xFFF59E0B);
      case _LetterState.absent:
        return isDark ? const Color(0xFF334155) : const Color(0xFF64748B);
      case _LetterState.empty:
        return c.cardSurface;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final keyStates = _keyboardStates();
    final isFr = lang == 'fr';
    final rows = isFr
        ? const ['AZERTYUIOP', 'QSDFGHJKLM', 'WXCVBN']
        : const ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];
    final attemptDisplay = min(_guesses.length + (_finished ? 0 : 1), _maxAttempts);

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
              tooltip: context.t('games.wordle_hint_letter'),
              onPressed: _finished || _revealedIndex != null ? null : _revealOneLetter,
              icon: const Icon(Icons.auto_awesome_rounded),
            ),
            IconButton(
              tooltip: context.t('games.restart'),
              onPressed: _pickNewWord,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
              children: [
                // Légende couleur claire + compteur d'essais
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                          Text(
                            context.t('games.wordle_tries', {
                              'len': '${_target.length}',
                              'cur': '$attemptDisplay',
                              'max': '$_maxAttempts',
                            }),
                            style: context.text.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: widget.game.color,
                            ),
                          ),
                          if (_revealedIndex != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                '#${_revealedIndex! + 1} = ${_target[_revealedIndex!]}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          _LegendDot(
                            color: const Color(0xFF10B981),
                            label: context.t('games.wordle_legend_correct'),
                          ),
                          _LegendDot(
                            color: const Color(0xFFF59E0B),
                            label: context.t('games.wordle_legend_present'),
                          ),
                          _LegendDot(
                            color: isDark ? const Color(0xFF475569) : const Color(0xFF64748B),
                            label: context.t('games.wordle_legend_absent'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Indice / définition du mot à deviner
                if (_hint.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: widget.game.color.withValues(alpha: isDark ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: widget.game.color.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lightbulb_rounded, size: 20, color: widget.game.color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _hint,
                            style: context.text.bodyMedium?.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),

                // Grille des tentatives
                ...List.generate(_maxAttempts, (rowIdx) {
                  final hasGuess = rowIdx < _guesses.length;
                  final isCurrent = rowIdx == _guesses.length && !_finished;
                  final word = hasGuess
                      ? _guesses[rowIdx]
                      : (isCurrent ? _current : '');
                  final eval = hasGuess ? _evaluate(word) : null;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_target.length, (colIdx) {
                        final hasChar = colIdx < word.length;
                        final ch = hasChar ? word[colIdx] : '';
                        final isGhostHint = !hasGuess &&
                            !hasChar &&
                            isCurrent &&
                            _revealedIndex == colIdx;
                        final state =
                            eval != null ? eval[colIdx] : _LetterState.empty;
                        final colored = state != _LetterState.empty;
                        final size = _target.length >= 7 ? 42.0 : 48.0;

                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: size,
                          height: size + 2,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _bgFor(state, c, isDark),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: colored
                                  ? Colors.transparent
                                  : (hasChar
                                      ? widget.game.color
                                      : (isGhostHint
                                          ? const Color(0xFF10B981)
                                          : c.border)),
                              width: hasChar || isGhostHint ? 2.0 : 1.2,
                            ),
                          ),
                          child: Text(
                            isGhostHint ? _target[colIdx] : ch,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: colored
                                  ? Colors.white
                                  : (isGhostHint
                                      ? const Color(0xFF10B981).withValues(alpha: 0.55)
                                      : c.textPrimary),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                }),

                if (_finished) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (_won ? c.success : c.error).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: (_won ? c.success : c.error).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _won
                              ? context.t('games.wordle_won', {'word': _target})
                              : context.t('games.wordle_lost', {'word': _target}),
                          textAlign: TextAlign.center,
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: _won ? c.success : c.error,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '+$_pointsEarned pts',
                          style: context.text.labelLarge?.copyWith(color: c.textPrimary),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: widget.game.color,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _pickNewWord,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(context.t('games.play_again')),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Clavier visuel responsive (AZERTY en FR, QWERTY sinon)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxKeyW = (constraints.maxWidth - 40) / 10;
                    final keyW = maxKeyW.clamp(28.0, 44.0);
                    return Column(
                      children: rows.asMap().entries.map((entry) {
                        final rowIdx = entry.key;
                        final letters = entry.value.split('');
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (rowIdx == 2)
                                _KeyBtn(
                                  icon: Icons.check_rounded,
                                  width: keyW * 1.55,
                                  bg: _current.length == _target.length
                                      ? const Color(0xFF10B981)
                                      : widget.game.color.withValues(alpha: 0.45),
                                  fg: Colors.white,
                                  onTap: _onSubmit,
                                ),
                              ...letters.map((ch) {
                                final st = keyStates[ch] ?? _LetterState.empty;
                                final colored = st != _LetterState.empty;
                                return _KeyBtn(
                                  label: ch,
                                  width: keyW,
                                  bg: colored ? _bgFor(st, c, isDark) : c.cardSurface,
                                  fg: colored ? Colors.white : c.textPrimary,
                                  onTap: () => _onLetter(ch),
                                );
                              }),
                              if (rowIdx == 2)
                                _KeyBtn(
                                  icon: Icons.backspace_outlined,
                                  width: keyW * 1.55,
                                  bg: c.subtleSurface,
                                  fg: c.textPrimary,
                                  onTap: _onBackspace,
                                ),
                            ],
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

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3.5),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: context.text.labelSmall?.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _KeyBtn extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final double width;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  const _KeyBtn({
    this.label,
    this.icon,
    required this.width,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            width: width,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: c.border.withValues(alpha: 0.45)),
            ),
            child: icon != null
                ? Icon(icon, size: 19, color: fg)
                : Text(
                    label ?? '',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
