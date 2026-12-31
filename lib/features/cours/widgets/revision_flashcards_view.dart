import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/utils/lesson_content_parser.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_chip.dart';

class RevisionFlashcardItem {
  final String lessonTitle;
  final LessonSection section;
  const RevisionFlashcardItem({
    required this.lessonTitle,
    required this.section,
  });
}

/// Mode Flashcards interactif 3D pour l'objectif « Révision express ».
/// - Recto : catégorie + question/titre déclencheur.
/// - Verso : réponse synthétique chirurgicale (markdown simple + code).
/// - Actions : « À revoir » (replace la carte en fin de paquet) / « Maîtrisé ».
/// - Raccourcis clavier Desktop : Espace (retourner), ← (à revoir), → (maîtrisé).
class RevisionFlashcardsView extends StatefulWidget {
  final List<RevisionFlashcardItem> cards;
  final VoidCallback onDeckCompleted;
  final VoidCallback? onStartExercises;
  final int exercicesCount;

  const RevisionFlashcardsView({
    super.key,
    required this.cards,
    required this.onDeckCompleted,
    this.onStartExercises,
    this.exercicesCount = 0,
  });

  @override
  State<RevisionFlashcardsView> createState() => _RevisionFlashcardsViewState();
}

class _RevisionFlashcardsViewState extends State<RevisionFlashcardsView>
    with SingleTickerProviderStateMixin {
  late List<RevisionFlashcardItem> _queue;
  final Set<int> _masteredOriginalIndices = {};
  final Map<RevisionFlashcardItem, int> _originalIndex = {};
  bool _isFlipped = false;
  bool _completed = false;
  late final AnimationController _flipCtrl;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _resetDeck();
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    super.dispose();
  }

  void _resetDeck() {
    _originalIndex.clear();
    for (var i = 0; i < widget.cards.length; i++) {
      _originalIndex[widget.cards[i]] = i;
    }
    _queue = List<RevisionFlashcardItem>.from(widget.cards);
    _masteredOriginalIndices.clear();
    _isFlipped = false;
    _completed = _queue.isEmpty;
    _flipCtrl.value = 0;
  }

  void _flip() {
    if (_completed || _queue.isEmpty) return;
    ChatSoundService.instance.playFlip();
    setState(() => _isFlipped = !_isFlipped);
    if (_isFlipped) {
      _flipCtrl.forward();
    } else {
      _flipCtrl.reverse();
    }
  }

  void _markMastered() {
    if (_completed || _queue.isEmpty) return;
    final card = _queue.removeAt(0);
    final idx = _originalIndex[card];
    if (idx != null) _masteredOriginalIndices.add(idx);
    _flipCtrl.value = 0;
    final deckDone = _queue.isEmpty;
    if (deckDone) {
      ChatSoundService.instance.playSuccess();
    } else {
      ChatSoundService.instance.playCorrect();
    }
    setState(() {
      _isFlipped = false;
      if (deckDone) {
        _completed = true;
        widget.onDeckCompleted();
      }
    });
  }

  void _markReviewAgain() {
    if (_completed || _queue.isEmpty) return;
    final card = _queue.removeAt(0);
    if (_queue.length >= 2) {
      _queue.insert(_queue.length, card);
    } else {
      _queue.add(card);
    }
    _flipCtrl.value = 0;
    setState(() => _isFlipped = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = widget.cards.length;
    final mastered = _masteredOriginalIndices.length;
    final progress = total > 0 ? mastered / total : 1.0;

    if (_completed) {
      return _buildCompletionView(context, total);
    }

    final current = _queue.first;
    final isDesktop = context.isDesktop;

    final flashcardStage = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.space): _flip,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _markMastered,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _markReviewAgain,
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDesktop) ...[
              _buildMobileHeader(context, mastered, total, progress),
              const SizedBox(height: 12),
            ],
            // Paquet empilé + carte 3D
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isDesktop ? 680 : double.infinity,
                    maxHeight: isDesktop ? 460 : double.infinity,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_queue.length > 2)
                        Positioned.fill(
                          top: 14,
                          left: 16,
                          right: 16,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.subtleSurface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: c.border.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        ),
                      if (_queue.length > 1)
                        Positioned.fill(
                          top: 7,
                          left: 8,
                          right: 8,
                          bottom: 7,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.cardSurface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: c.border),
                            ),
                          ),
                        ),
                      Positioned.fill(
                        bottom: _queue.length > 1 ? 14 : 0,
                        child: GestureDetector(
                          onTap: _flip,
                          child: AnimatedBuilder(
                            animation: _flipCtrl,
                            builder: (context, _) {
                              final angle = _flipCtrl.value * math.pi;
                              final showBack = angle > math.pi / 2;
                              return Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.001)
                                  ..rotateY(angle),
                                child: showBack
                                    ? Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..rotateY(math.pi),
                                        child: _buildCardBack(context, current),
                                      )
                                    : _buildCardFront(context, current),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Actions bas de carte
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? 680 : double.infinity,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _markReviewAgain,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.warning,
                          side: BorderSide(color: c.warning),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: Text(
                          context.t('flashcards.review_again'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filledTonal(
                      tooltip: context.t('flashcards.flip_tooltip'),
                      onPressed: _flip,
                      icon: const Icon(Icons.flip_rounded),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _markMastered,
                        style: FilledButton.styleFrom(
                          backgroundColor: c.success,
                          foregroundColor: c.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          context.t('flashcards.mastered'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!isDesktop) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: flashcardStage,
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: flashcardStage),
          const SizedBox(width: 24),
          SizedBox(
            width: 296,
            child: SingleChildScrollView(
              child: AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppBadge(
                      label: context.t('flashcards.badge_mode'),
                      icon: Icons.bolt_rounded,
                      tone: AppSemanticTone.warning,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.t('flashcards.deck_progress', {
                        'mastered': '$mastered',
                        'total': '$total',
                      }),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: c.subtleSurface,
                        color: c.success,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.t('flashcards.remaining', {
                        'count': '${_queue.length}',
                      }),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(total, (i) {
                        final done = _masteredOriginalIndices.contains(i);
                        final isCurr = _originalIndex[current] == i;
                        return Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: done
                                ? c.success.withValues(alpha: 0.16)
                                : (isCurr
                                      ? c.primaryContainer
                                      : c.subtleSurface),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: isCurr
                                  ? c.primary
                                  : (done ? c.success : c.border),
                            ),
                          ),
                          child: done
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 13,
                                  color: c.success,
                                )
                              : Text(
                                  '${i + 1}',
                                  style: context.text.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: isCurr
                                        ? c.primary
                                        : c.textSecondary,
                                  ),
                                ),
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.keyboard_rounded,
                            size: 16,
                            color: c.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.t('flashcards.keyboard_hint'),
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 11,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onStartExercises != null &&
                        widget.exercicesCount > 0) ...[
                      const SizedBox(height: 16),
                      AppButton(
                        label: context.t('flashcards.start_quiz', {
                          'count': '${widget.exercicesCount}',
                        }),
                        icon: Icons.quiz_rounded,
                        variant: AppButtonVariant.outlined,
                        fullWidth: true,
                        onPressed: widget.onStartExercises,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHeader(
    BuildContext context,
    int mastered,
    int total,
    double progress,
  ) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppBadge(
              label: context.t('flashcards.badge_mode'),
              icon: Icons.bolt_rounded,
              tone: AppSemanticTone.warning,
            ),
            const Spacer(),
            Text(
              context.t('flashcards.deck_progress', {
                'mastered': '$mastered',
                'total': '$total',
              }),
              style: context.text.labelMedium?.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: c.subtleSurface,
            color: c.success,
          ),
        ),
      ],
    );
  }

  Widget _buildCardFront(BuildContext context, RevisionFlashcardItem item) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.primary.withValues(alpha: 0.35), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: c.primary.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              AppBadge(
                label: context.t('flashcards.front_label'),
                icon: Icons.psychology_rounded,
                tone: AppSemanticTone.primary,
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  item.lessonTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            item.section.title,
            textAlign: TextAlign.center,
            style: context.text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
              height: 1.35,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app_rounded, size: 15, color: c.primary),
                const SizedBox(width: 6),
                Text(
                  context.isDesktop
                      ? context.t('flashcards.tap_to_flip_desktop')
                      : context.t('flashcards.tap_to_flip'),
                  style: context.text.labelSmall?.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardBack(BuildContext context, RevisionFlashcardItem item) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.success.withValues(alpha: 0.45), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: c.success.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppBadge(
                label: context.t('flashcards.back_label'),
                icon: Icons.bolt_rounded,
                tone: AppSemanticTone.success,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.divider),
          const SizedBox(height: 14),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _buildFormattedBackBody(context, item.section),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedBackBody(BuildContext context, LessonSection section) {
    final c = context.colors;
    final body = section.bodyText.trim();
    final lines = body.split('\n');
    final widgets = <Widget>[];
    final codeBuffer = <String>[];
    bool inCode = false;

    void flushCode() {
      if (codeBuffer.isEmpty) return;
      widgets.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: SelectableText(
            codeBuffer.join('\n'),
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              color: c.textPrimary,
              height: 1.45,
            ),
          ),
        ),
      );
      codeBuffer.clear();
    }

    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.trim().startsWith('```')) {
        if (inCode) {
          flushCode();
          inCode = false;
        } else {
          inCode = true;
        }
        continue;
      }
      if (inCode) {
        codeBuffer.add(line);
        continue;
      }
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 8));
        continue;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _buildRichLine(context, line.trim()),
        ),
      );
    }
    if (inCode) flushCode();

    for (final tip in section.reveals) {
      widgets.add(
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.warning.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.warning.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lightbulb_rounded, size: 15, color: c.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tip.title,
                      style: context.text.labelLarge?.copyWith(
                        color: c.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                tip.content,
                style: context.text.bodySmall?.copyWith(
                  color: c.textPrimary,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildRichLine(BuildContext context, String text) {
    final c = context.colors;
    final baseStyle = context.text.bodyLarge!.copyWith(
      color: c.textPrimary,
      height: 1.5,
      fontSize: 15.5,
    );
    final spans = <InlineSpan>[];
    final exp = RegExp(r'\*\*(.+?)\*\*');
    var start = 0;
    for (final m in exp.allMatches(text)) {
      if (m.start > start) {
        spans.add(TextSpan(text: text.substring(start, m.start)));
      }
      spans.add(
        TextSpan(
          text: m.group(1),
          style: TextStyle(fontWeight: FontWeight.w800, color: c.primary),
        ),
      );
      start = m.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return RichText(text: TextSpan(style: baseStyle, children: spans));
  }

  Widget _buildCompletionView(BuildContext context, int total) {
    final c = context.colors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AppCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: c.success.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.verified_rounded,
                    color: c.success,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  context.t('flashcards.done_title'),
                  textAlign: TextAlign.center,
                  style: context.text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.t('flashcards.done_sub', {'count': '$total'}),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                if (widget.onStartExercises != null &&
                    widget.exercicesCount > 0) ...[
                  AppButton(
                    label: context.t('flashcards.start_quiz', {
                      'count': '${widget.exercicesCount}',
                    }),
                    icon: Icons.quiz_rounded,
                    fullWidth: true,
                    onPressed: widget.onStartExercises,
                  ),
                  const SizedBox(height: 10),
                ],
                AppButton(
                  label: context.t('flashcards.restart_deck'),
                  icon: Icons.replay_rounded,
                  variant: AppButtonVariant.outlined,
                  fullWidth: true,
                  onPressed: () => setState(_resetDeck),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
