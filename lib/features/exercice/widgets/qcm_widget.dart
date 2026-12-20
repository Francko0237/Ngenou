import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/exercice.dart';
import '../../../core/widgets/app_button.dart';

class QcmWidget extends StatefulWidget {
  final Exercice exercice;
  final Function(bool) onValidate;

  const QcmWidget({
    super.key,
    required this.exercice,
    required this.onValidate,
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
    // Évite que le relâchement du tap sur « Continuer » touche le QCM suivant.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onValidate(_selectedIndex == widget.exercice.bonneReponseIndex);
    });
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

    final prefixLetter = String.fromCharCode(65 + index); // A, B, C, D...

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
        borderRadius: BorderRadius.circular(AppRadius.chip + 2),
        child: InkWell(
          onTap: _hasValidated ? null : () => _selectOption(index),
          borderRadius: BorderRadius.circular(AppRadius.chip + 2),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: cardBgColor,
              borderRadius: BorderRadius.circular(AppRadius.chip + 2),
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
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    prefixLetter,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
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
                      fontSize: 15.5,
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: isDark ? 0.1 : 0.06),
        borderRadius: BorderRadius.circular(AppRadius.chip + 2),
        border: Border.all(
          color: c.primary.withValues(alpha: 0.22),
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
    final c = context.colors;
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
              Text(
                widget.exercice.question,
                style: context.text.headlineSmall?.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 24),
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
                const SizedBox(height: 12),
                _buildExplanationBox(context),
              ],
              const SizedBox(height: 22),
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
                Text(
                  widget.exercice.question,
                  style: context.text.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 24),
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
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
        const SizedBox(height: 12),
        actionButton,
      ],
    );
  }
}
