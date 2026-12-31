import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/daily_challenge.dart';
import '../../../core/services/chat_sound_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_chip.dart';

/// Widget interactif permettant à l'utilisateur de répondre à un défi QCM.
/// Affiche la question, les 4 options (A/B/C/D), valide la réponse avec retour
/// visuel coloré (vert = correct, rouge = incorrect), et affiche l'explication.
class QcmSolveWidget extends StatefulWidget {
  final DailyChallenge challenge;
  final int challengeIndex;
  final void Function(int optionIndex) onAnswer;
  final VoidCallback onNext;

  const QcmSolveWidget({
    super.key,
    required this.challenge,
    required this.challengeIndex,
    required this.onAnswer,
    required this.onNext,
  });

  @override
  State<QcmSolveWidget> createState() => _QcmSolveWidgetState();
}

class _QcmSolveWidgetState extends State<QcmSolveWidget>
    with TickerProviderStateMixin {
  int? _selectedIndex;
  bool _revealed = false;
  late AnimationController _revealCtrl;
  late Animation<double> _revealAnim;

  @override
  void initState() {
    super.initState();
    // Si déjà répondu (session rechargée), on affiche directement la correction.
    if (widget.challenge.userAnswerIndex != null) {
      _selectedIndex = widget.challenge.userAnswerIndex;
      _revealed = true;
    }
    _revealCtrl = AnimationController(
      vsync: this,
      duration: AppDurations.slow,
    );
    _revealAnim = CurvedAnimation(parent: _revealCtrl, curve: Curves.easeOut);
    if (_revealed) _revealCtrl.value = 1.0;
  }

  @override
  void dispose() {
    _revealCtrl.dispose();
    super.dispose();
  }

  void _handleOptionTap(int index) {
    if (_revealed) return;
    setState(() {
      _selectedIndex = index;
      _revealed = true;
    });
    if (index == widget.challenge.bonneReponseIndex) {
      ChatSoundService.instance.playCorrect();
    } else {
      ChatSoundService.instance.playWrong();
    }
    _revealCtrl.forward();
    widget.onAnswer(index);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final challenge = widget.challenge;
    const labels = ['A', 'B', 'C', 'D'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Question (Flashcard QCM) ────────────────────────────────────────
        Stack(
          children: [
            Positioned.fill(
              top: 6,
              left: 8,
              right: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.border.withValues(alpha: 0.6)),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: c.cardSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _revealed
                      ? ((_selectedIndex == challenge.bonneReponseIndex)
                            ? c.success.withValues(alpha: 0.5)
                            : c.error.withValues(alpha: 0.5))
                      : c.primary.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppBadge(
                        label: challenge.matiereNom,
                        tone: AppSemanticTone.primary,
                      ),
                      const Spacer(),
                      AppBadge(
                        label: context.t('exercise_ui.flashcard_qcm_badge'),
                        icon: Icons.style_rounded,
                        tone: AppSemanticTone.info,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.only(left: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: c.primary, width: 3),
                      ),
                    ),
                    child: Text(
                      challenge.question,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ── Options ─────────────────────────────────────────────────────────
        ...List.generate(challenge.options.length, (i) {
          final isCorrect = i == challenge.bonneReponseIndex;
          final isSelected = i == _selectedIndex;

          Color bgColor = c.subtleSurface;
          Color borderColor = c.border;
          Color labelColor = c.primary;
          Color textColor = c.textPrimary;

          if (_revealed) {
            if (isCorrect) {
              bgColor = c.success.withValues(alpha: 0.14);
              borderColor = c.success;
              labelColor = c.success;
            } else if (isSelected && !isCorrect) {
              bgColor = c.error.withValues(alpha: 0.12);
              borderColor = c.error;
              labelColor = c.error;
            }
          } else if (isSelected) {
            bgColor = c.primaryContainer;
            borderColor = c.primary;
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _revealed ? null : () => _handleOptionTap(i),
                borderRadius: BorderRadius.circular(AppRadius.button),
                child: AnimatedContainer(
                  duration: AppDurations.normal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    border: Border.all(color: borderColor, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: labelColor.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          labels[i],
                          style: context.text.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: labelColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          challenge.options[i],
                          style: context.text.bodyMedium?.copyWith(
                            color: textColor,
                            fontWeight: isCorrect && _revealed
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (_revealed && isCorrect)
                        Icon(Icons.check_circle, color: c.success, size: 20),
                      if (_revealed && isSelected && !isCorrect)
                        Icon(Icons.cancel, color: c.error, size: 20),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),

        // ── Explication (animée à l'apparition) ─────────────────────────────
        FadeTransition(
          opacity: _revealAnim,
          child: _revealed
              ? Container(
                  margin: const EdgeInsets.only(top: AppSpacing.sm),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.info.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.info.withValues(alpha: 0.28)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline,
                            size: 16,
                            color: c.warning,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.t('defis.explanation'),
                            style: context.text.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        challenge.explication,
                        style: context.text.bodyMedium?.copyWith(
                          fontSize: 13,
                          height: 1.45,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // ── Bouton Suivant ───────────────────────────────────────────────────
        if (_revealed) ...[
          const SizedBox(height: 20),
          AppButton(
            label: context.t('defis.next_challenge'),
            icon: Icons.arrow_forward_rounded,
            fullWidth: true,
            onPressed: widget.onNext,
          ),
        ],
      ],
    );
  }
}
