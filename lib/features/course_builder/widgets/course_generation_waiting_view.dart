import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/deep_seek_model.dart';
import '../../../core/widgets/ngenou_branded_loader.dart';

/// Écran d'attente interactif, dynamique et signé Ngenou pendant la génération
/// d'un cours par l'IA.
/// Conserve les 12 étapes SVG cycliques, le chronomètre, le carrousel d'astuces
/// pédagogiques et le bouton d'annulation.
class CourseGenerationWaitingView extends StatefulWidget {
  final bool isDark;
  final Color primary;
  final DeepSeekModel model;
  final String courseName;
  final VoidCallback onCancel;

  const CourseGenerationWaitingView({
    super.key,
    required this.isDark,
    required this.primary,
    required this.model,
    required this.courseName,
    required this.onCancel,
  });

  @override
  State<CourseGenerationWaitingView> createState() =>
      _CourseGenerationWaitingViewState();
}

class _StageInfo {
  final String svgAsset;
  final String title;
  final String subtitle;
  final Color accentColor;

  const _StageInfo({
    required this.svgAsset,
    required this.title,
    required this.subtitle,
    required this.accentColor,
  });
}

class _CourseGenerationWaitingViewState
    extends State<CourseGenerationWaitingView> {
  Timer? _stageTimer;
  Timer? _elapsedTimer;
  int _currentStageIndex = 0;
  int _elapsedSeconds = 0;
  int _tipIndex = 0;

  static const List<_StageInfo> _stages = [
    _StageInfo(
      svgAsset: 'assets/icons/outline/bulb.svg',
      title: 'builder_ui.stage_0_title',
      subtitle: 'builder_ui.stage_0_sub',
      accentColor: Color(0xFFF59E0B),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/book.svg',
      title: 'builder_ui.stage_1_title',
      subtitle: 'builder_ui.stage_1_sub',
      accentColor: Color(0xFF3B82F6),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/brain.svg',
      title: 'builder_ui.stage_2_title',
      subtitle: 'builder_ui.stage_2_sub',
      accentColor: Color(0xFF8B5CF6),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/notes.svg',
      title: 'builder_ui.stage_3_title',
      subtitle: 'builder_ui.stage_3_sub',
      accentColor: Color(0xFF10B981),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/checklist.svg',
      title: 'builder_ui.stage_4_title',
      subtitle: 'builder_ui.stage_4_sub',
      accentColor: Color(0xFF06B6D4),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/puzzle.svg',
      title: 'builder_ui.stage_5_title',
      subtitle: 'builder_ui.stage_5_sub',
      accentColor: Color(0xFFEC4899),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/flask.svg',
      title: 'builder_ui.stage_6_title',
      subtitle: 'builder_ui.stage_6_sub',
      accentColor: Color(0xFF14B8A6),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/code.svg',
      title: 'builder_ui.stage_7_title',
      subtitle: 'builder_ui.stage_7_sub',
      accentColor: Color(0xFF6366F1),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/target.svg',
      title: 'builder_ui.stage_8_title',
      subtitle: 'builder_ui.stage_8_sub',
      accentColor: Color(0xFFF97316),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/school.svg',
      title: 'builder_ui.stage_9_title',
      subtitle: 'builder_ui.stage_9_sub',
      accentColor: Color(0xFF0284C7),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/star.svg',
      title: 'builder_ui.stage_10_title',
      subtitle: 'builder_ui.stage_10_sub',
      accentColor: Color(0xFFEAB308),
    ),
    _StageInfo(
      svgAsset: 'assets/icons/outline/rocket.svg',
      title: 'builder_ui.stage_11_title',
      subtitle: 'builder_ui.stage_11_sub',
      accentColor: Color(0xFFEF4444),
    ),
  ];

  static const List<String> _tips = [
    'builder_ui.tip_0',
    'builder_ui.tip_1',
    'builder_ui.tip_2',
    'builder_ui.tip_3',
    'builder_ui.tip_4',
    'builder_ui.tip_5',
  ];

  @override
  void initState() {
    super.initState();

    _stageTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (mounted) {
        setState(() {
          _currentStageIndex = (_currentStageIndex + 1) % _stages.length;
        });
      }
    });

    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _elapsedSeconds++;
          if (_elapsedSeconds % 7 == 0) {
            _tipIndex = (_tipIndex + 1) % _tips.length;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _elapsedTimer?.cancel();
    super.dispose();
  }

  String _formatElapsed(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _previousStage() {
    setState(() {
      _currentStageIndex =
          (_currentStageIndex - 1 + _stages.length) % _stages.length;
    });
  }

  void _nextStage() {
    setState(() {
      _currentStageIndex = (_currentStageIndex + 1) % _stages.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stage = _stages[_currentStageIndex];
    final isPro = widget.model == DeepSeekModel.pro;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 560,
                minHeight: constraints.maxHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // ─── En-tête : Fermer, Signature Ngenou, Modèle & Chrono ──
                    Column(
                      children: [
                        Row(
                          children: [
                            Tooltip(
                              message: context.t(
                                'builder_ui.cancel_generation',
                              ),
                              child: Material(
                                color: c.cardSurface,
                                shape: CircleBorder(
                                  side: BorderSide(color: c.border),
                                ),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: widget.onCancel,
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Center(
                                child: NgenouBrandSignature(
                                  label: context.t(
                                    'builder_ui.gen_brand_badge',
                                  ),
                                  accentColor: c.primary,
                                  compact: constraints.maxWidth < 430,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: c.cardSurface,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(color: c.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.timer_outlined,
                                    size: 13,
                                    color: c.textSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _formatElapsed(_elapsedSeconds),
                                    style: context.text.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Nom du cours + badge modèle
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (widget.courseName.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(color: c.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_stories_rounded,
                                      size: 15,
                                      color: c.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        widget.courseName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.labelMedium
                                            ?.copyWith(
                                              color: c.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: isPro
                                    ? const Color(0xFF8B5CF6)
                                        .withValues(alpha: 0.14)
                                    : c.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(
                                  color: isPro
                                      ? const Color(0xFF8B5CF6)
                                          .withValues(alpha: 0.34)
                                      : c.primary.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isPro
                                        ? Icons.diamond_rounded
                                        : Icons.bolt_rounded,
                                    size: 14,
                                    color: isPro
                                        ? const Color(0xFF8B5CF6)
                                        : c.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isPro ? 'Ngenou IA Pro' : 'Ngenou IA Flash',
                                    style: context.text.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: isPro
                                          ? const Color(0xFF8B5CF6)
                                          : c.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // ─── Centre : Médaillon Ngenou + Étape interactive ────────
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onHorizontalDragEnd: (details) {
                            if (details.primaryVelocity != null) {
                              if (details.primaryVelocity! < 0) {
                                _nextStage();
                              } else if (details.primaryVelocity! > 0) {
                                _previousStage();
                              }
                            }
                          },
                          child: NgenouBrandMedallion(
                            size: 132,
                            accentColor: stage.accentColor,
                            onTap: _nextStage,
                            badgeChild: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 350),
                              transitionBuilder: (child, anim) =>
                                  FadeTransition(
                                    opacity: anim,
                                    child: ScaleTransition(
                                      scale: anim,
                                      child: child,
                                    ),
                                  ),
                              child: SvgPicture.asset(
                                stage.svgAsset,
                                key: ValueKey<String>(stage.svgAsset),
                                width: 20,
                                height: 20,
                                colorFilter: const ColorFilter.mode(
                                  Colors.white,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Étape courante (ex : Étape 4 sur 12)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: stage.accentColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            context.t('builder_ui.step_of', {
                              'current': '${_currentStageIndex + 1}',
                              'total': '${_stages.length}',
                            }),
                            style: context.text.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: stage.accentColor,
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Titre animé de l'étape
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          child: Text(
                            context.t(stage.title),
                            key: ValueKey<String>(stage.title),
                            textAlign: TextAlign.center,
                            style: context.text.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Sous-titre / description didactique
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            child: Text(
                              context.t(stage.subtitle),
                              key: ValueKey<String>(stage.subtitle),
                              textAlign: TextAlign.center,
                              style: context.text.bodyMedium?.copyWith(
                                height: 1.45,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Barre de progression fluide aux couleurs de l'étape
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: NgenouShimmerProgressBar(
                            color: stage.accentColor,
                            height: 6,
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Indicateurs à bulles interactifs (12 points)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(_stages.length, (idx) {
                            final isActive = idx == _currentStageIndex;
                            return GestureDetector(
                              onTap: () {
                                setState(() => _currentStageIndex = idx);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2.5,
                                ),
                                width: isActive ? 22 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? stage.accentColor
                                      : c.border,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // ─── Pied de page : Astuce interactive + Annuler ──────────
                    Column(
                      children: [
                        Material(
                          color: c.cardSurface,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            onTap: () {
                              setState(() {
                                _tipIndex = (_tipIndex + 1) % _tips.length;
                              });
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.card,
                                ),
                                border: Border.all(color: c.border),
                                boxShadow: isDark
                                    ? null
                                    : AppShadows.cardLight(),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: c.warning.withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.lightbulb_outline_rounded,
                                      size: 16,
                                      color: c.warning,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 300,
                                      ),
                                      child: Text(
                                        context.t(_tips[_tipIndex]),
                                        key: ValueKey<int>(_tipIndex),
                                        style: context.text.bodySmall?.copyWith(
                                          height: 1.4,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.touch_app_outlined,
                                    size: 15,
                                    color: c.textDisabled,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: widget.onCancel,
                            icon: Icon(
                              Icons.stop_circle_outlined,
                              size: 18,
                              color: c.error,
                            ),
                            label: Text(
                              context.t('builder_ui.cancel_generation'),
                              style: context.text.labelLarge?.copyWith(
                                color: c.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: c.error.withValues(alpha: 0.4),
                              ),
                              backgroundColor: c.error.withValues(alpha: 0.07),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
