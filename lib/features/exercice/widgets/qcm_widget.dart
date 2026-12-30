import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/exercice.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_chip.dart';

class QcmWidget extends StatefulWidget {
  final Exercice exercice;
  final Function(bool) onValidate;
  final int? questionNumber;
  final int? totalQuestions;
  final String? courseObjectif;

  const QcmWidget({
    super.key,
    required this.exercice,
    required this.onValidate,
    this.questionNumber,
    this.totalQuestions,
    this.courseObjectif,
  });

  @override
  State<QcmWidget> createState() => _QcmWidgetState();
}

class _QcmWidgetState extends State<QcmWidget> {
  int? _selectedIndex;
  int? _hoveredIndex;
  bool _hasValidated = false;

  @override
  void didUpdateWidget(QcmWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercice.id != widget.exercice.id) {
      _selectedIndex = null;
      _hoveredIndex = null;
      _hasValidated = false;
    }
  }

  void _selectOption(int index) {
    if (_hasValidated || index < 0 || index >= widget.exercice.options.length) {
      return;
    }
    setState(() => _selectedIndex = index);
  }

  void _onPressed() {
    if (_selectedIndex == null) return;
    if (!_hasValidated) {
      setState(() => _hasValidated = true);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onValidate(_selectedIndex == widget.exercice.bonneReponseIndex);
    });
  }

  Widget _buildFlashcardHeader(BuildContext context) {
    final c = context.colors;
    final isCorrect = _selectedIndex == widget.exercice.bonneReponseIndex;
    final isRevision = widget.courseObjectif == 'revision';
    final isCulture = widget.courseObjectif == 'culture';

    final (modeLabel, modeIcon, modeTone) = isRevision
        ? (
            context.t('exercise_ui.flashcard_revision_badge'),
            Icons.bolt_rounded,
            AppSemanticTone.warning,
          )
        : isCulture
        ? (
            context.t('exercise_ui.flashcard_culture_badge'),
            Icons.auto_stories_rounded,
            AppSemanticTone.info,
          )
        : (
            context.t('exercise_ui.flashcard_qcm_badge'),
            Icons.style_rounded,
            AppSemanticTone.primary,
          );

    return Row(
      children: [
        AppBadge(label: modeLabel, icon: modeIcon, tone: modeTone),
        const SizedBox(width: 8),
        if (widget.questionNumber != null && widget.totalQuestions != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: c.border),
            ),
            child: Text(
              context.t('exercise_ui.question_of', {
                'current': '${widget.questionNumber}',
                'total': '${widget.totalQuestions}',
              }),
              style: context.text.labelSmall?.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const Spacer(),
        if (_hasValidated)
          AppBadge(
            label: isCorrect
                ? context.t('exercise_ui.status_correct_pill')
                : context.t('exercise_ui.status_review_pill'),
            icon: isCorrect
                ? Icons.check_circle_rounded
                : Icons.replay_rounded,
            tone: isCorrect ? AppSemanticTone.success : AppSemanticTone.error,
          ),
      ],
    );
  }

  Widget _buildQuestionCard(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCorrect = _selectedIndex == widget.exercice.bonneReponseIndex;

    final accentColor = _hasValidated
        ? (isCorrect ? c.success : c.error)
        : (widget.courseObjectif == 'revision' ? c.warning : c.primary);

    return Stack(
      children: [
        // Carte d'arrière-plan (effet paquet de flashcards)
        Positioned.fill(
          top: 8,
          left: 10,
          right: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.border.withValues(alpha: 0.55)),
            ),
          ),
        ),
        // Carte question principale
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.cardSurface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: accentColor.withValues(alpha: _hasValidated ? 0.55 : 0.30),
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildFlashcardHeader(context),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.only(left: 14),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: accentColor, width: 3.5),
                  ),
                ),
                child: Text(
                  widget.exercice.question,
                  style: context.text.titleLarge?.copyWith(
                    fontSize: context.isDesktop ? 20 : 18.5,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                    height: 1.38,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOptionTile(BuildContext context, int index) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final choix = widget.exercice.options[index];
    final isCorrect = index == widget.exercice.bonneReponseIndex;
    final isSelected = _selectedIndex == index;
    final isHovered = _hoveredIndex == index && !_hasValidated;

    Color cardBgColor = c.cardSurface;
    Color borderColor = c.border;
    Color prefixBgColor = c.subtleSurface;
    Color prefixTextColor = c.textSecondary;
    Widget? suffixIcon;

    if (_hasValidated) {
      if (isCorrect) {
        cardBgColor = c.success.withValues(alpha: isDark ? 0.16 : 0.09);
        borderColor = c.success;
        prefixBgColor = c.success;
        prefixTextColor = c.onPrimary;
        suffixIcon = Icon(
          Icons.check_circle_rounded,
          color: c.success,
          size: 22,
        );
      } else if (isSelected && !isCorrect) {
        cardBgColor = c.error.withValues(alpha: isDark ? 0.16 : 0.09);
        borderColor = c.error;
        prefixBgColor = c.error;
        prefixTextColor = c.onPrimary;
        suffixIcon = Icon(Icons.cancel_rounded, color: c.error, size: 22);
      }
    } else if (isSelected) {
      cardBgColor = c.primaryContainer.withValues(alpha: isDark ? 0.45 : 0.75);
      borderColor = c.primary;
      prefixBgColor = c.primary;
      prefixTextColor = c.onPrimary;
    } else if (isHovered) {
      cardBgColor = c.subtleSurface;
      borderColor = c.primary.withValues(alpha: 0.45);
      prefixBgColor = c.primaryContainer;
      prefixTextColor = c.primary;
    }

    final prefixLetter = String.fromCharCode(65 + index);

    return MouseRegion(
      cursor: _hasValidated
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) {
        if (_hoveredIndex == index) setState(() => _hoveredIndex = null);
      },
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: _hasValidated ? null : () => _selectOption(index),
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: cardBgColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: borderColor,
                width: isSelected || (_hasValidated && isCorrect) ? 2 : 1,
              ),
              boxShadow: isSelected && !_hasValidated
                  ? [
                      BoxShadow(
                        color: c.primary.withValues(alpha: 0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: AppDurations.fast,
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: prefixBgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    prefixLetter,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: prefixTextColor,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    choix,
                    style: context.text.bodyLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: c.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ),
                if (suffixIcon != null) ...[
                  const SizedBox(width: 8),
                  suffixIcon,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExplanationBox(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: AppDurations.normal,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: c.primary.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, color: c.primary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('exercise_ui.explanation'),
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.exercice.explication!,
                  style: context.text.bodyMedium?.copyWith(
                    color: c.textPrimary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.exercice.options;
    final isDesktop = context.isDesktop;
    final hasExplanation =
        _hasValidated &&
        widget.exercice.explication != null &&
        widget.exercice.explication!.isNotEmpty;

    final actionButton = AppButton(
      label: _hasValidated
          ? context.t('exercise_ui.continue_btn')
          : context.t('exercise_ui.validate_answer'),
      icon: _hasValidated
          ? Icons.arrow_forward_rounded
          : Icons.check_circle_outline_rounded,
      fullWidth: !isDesktop,
      onPressed: _selectedIndex == null ? null : _onPressed,
    );

    if (isDesktop) {
      final useGrid =
          options.length >= 2 &&
          options.length <= 4 &&
          options.every((o) => o.length <= 65);

      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.digit1): () =>
              _selectOption(0),
          const SingleActivator(LogicalKeyboardKey.digit2): () =>
              _selectOption(1),
          const SingleActivator(LogicalKeyboardKey.digit3): () =>
              _selectOption(2),
          const SingleActivator(LogicalKeyboardKey.digit4): () =>
              _selectOption(3),
          const SingleActivator(LogicalKeyboardKey.keyA): () =>
              _selectOption(0),
          const SingleActivator(LogicalKeyboardKey.keyB): () =>
              _selectOption(1),
          const SingleActivator(LogicalKeyboardKey.keyC): () =>
              _selectOption(2),
          const SingleActivator(LogicalKeyboardKey.keyD): () =>
              _selectOption(3),
          const SingleActivator(LogicalKeyboardKey.enter): _onPressed,
        },
        child: Focus(
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildQuestionCard(context),
              const SizedBox(height: 18),
              if (useGrid)
                for (var i = 0; i < options.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildOptionTile(context, i)),
                        const SizedBox(width: 12),
                        if (i + 1 < options.length)
                          Expanded(child: _buildOptionTile(context, i + 1))
                        else
                          const Expanded(child: SizedBox.shrink()),
                      ],
                    ),
                  )
              else
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildOptionTile(context, i),
                  ),
              if (hasExplanation) ...[
                const SizedBox(height: 8),
                _buildExplanationBox(context),
              ],
              const SizedBox(height: 20),
              Align(alignment: Alignment.centerRight, child: actionButton),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildQuestionCard(context),
                const SizedBox(height: 16),
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildOptionTile(context, i),
                  ),
                if (hasExplanation) ...[
                  const SizedBox(height: 8),
                  _buildExplanationBox(context),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        actionButton,
      ],
    );
  }
}
