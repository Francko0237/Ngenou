import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../app.dart';
import '../../core/database/database_helper.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/exercice.dart';
import '../../core/models/score.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/badge_service.dart';
import '../../core/services/resultat_cache.dart';
import '../../core/services/sync_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../modules/modules_registry.dart';
import 'widgets/editeur_widget.dart';
import 'widgets/qcm_widget.dart';

class ExercicePage extends StatefulWidget {
  final String matiereId;
  final String notionId;
  final int index;
  final int currentScore;

  const ExercicePage({
    super.key,
    required this.matiereId,
    required this.notionId,
    required this.index,
    this.currentScore = 0,
  });

  @override
  State<ExercicePage> createState() => _ExercicePageState();
}

class _ExercicePageState extends State<ExercicePage> {
  late List<Exercice> _exercices;
  late List<bool?> _results;
  late int _currentIndex;
  late int _score;

  @override
  void initState() {
    super.initState();
    _exercices = ModulesRegistry.getExercicesByNotion(
      widget.matiereId,
      widget.notionId,
    ).where((e) => e.type != TypeExercice.qro).toList();
    _results = List<bool?>.filled(_exercices.length, null);
    _currentIndex = widget.index.clamp(
      0,
      _exercices.isNotEmpty ? _exercices.length - 1 : 0,
    );
    _score = widget.currentScore;
  }

  void _onValidate(bool success) async {
    _results[_currentIndex] = success;
    if (success) _score++;

    await context.read<ProgressionProvider>().saveTestResult(
      widget.matiereId,
      widget.notionId,
      success,
    );

    if (_currentIndex < _exercices.length - 1) {
      setState(() => _currentIndex++);
    } else {
      final total = _exercices.length;
      final pourcentage = total > 0 ? (_score / total) * 100 : 0.0;
      final score = Score(
        matiereId: widget.matiereId,
        notionId: widget.notionId,
        exerciceId: _exercices.last.id,
        score: _score,
        total: total,
        pourcentage: pourcentage,
        dateTentative: DateTime.now(),
        tentativeNum: 1,
      );
      await DatabaseHelper.instance.insertScore(score);
      if (mounted) {
        // Mettre à jour immédiatement la progression de la notion et les stats du dashboard
        await context.read<ProgressionProvider>().completeNotionSeries(
          matiereId: widget.matiereId,
          notionId: widget.notionId,
          score: _score,
          total: total,
        );

        if (mounted) {
          // Lancer la synchronisation distante en tâche de fond silencieuse
          SyncService.instance.syncAll();

          // Naviguer vers les résultats avec cache et paramètres de sécurité
          ResultatCache.lastScore = score;
          context.push(
            '/resultat?matiereId=${widget.matiereId}&notionId=${widget.notionId}&score=$_score&total=$total',
            extra: score,
          );
          // Badges d'apprentissage uniquement — pas les badges de création cours/projet
          Future.delayed(const Duration(milliseconds: 400), () {
            final ctx = rootNavigatorKey.currentContext;
            if (ctx != null && ctx.mounted) {
              BadgeService.instance.checkAndUnlock(
                ctx,
                categories: {
                  'learning',
                  'excellence',
                  'algo',
                  'streak',
                  'activity',
                },
              );
            }
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    if (_exercices.isEmpty) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: Text(
            context.t('courses.exercises'),
            style: context.text.titleLarge,
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/cours/${widget.matiereId}'),
          ),
        ),
        body: AppEmptyState(
          icon: Icons.quiz_outlined,
          title: context.t('exercise_ui.no_exercises_title'),
          subtitle: context.t('exercise_ui.no_exercises_sub'),
          actionLabel: context.t('lesson_ui.back_to_lessons_list'),
          onAction: () => context.go('/cours/${widget.matiereId}'),
        ),
      );
    }

    final exercice = _exercices[_currentIndex];
    final progress = (_currentIndex + 1) / _exercices.length;
    final isDesktop = context.isDesktop;
    final matiere = ModulesRegistry.getMatiere(widget.matiereId);
    final notion = ModulesRegistry.getNotions(
      widget.matiereId,
    ).where((n) => n.id == widget.notionId).firstOrNull;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: isDesktop ? c.background : Colors.transparent,
        iconTheme: IconThemeData(color: c.textPrimary),
        bottom: isDesktop
            ? PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, color: c.divider),
              )
            : null,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: context.t('lesson_ui.back_to_course'),
          onPressed: () => context.go('/cours/${widget.matiereId}'),
        ),
        title: isDesktop
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    [
                      if (matiere != null) matiere.nom,
                      context.t('courses.exercises'),
                    ].join('  •  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    notion?.titre ?? context.t('courses.exercises'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('exercise_ui.exercise_progress', {
                      'current': '${_currentIndex + 1}',
                      'total': '${_exercices.length}',
                    }),
                    style: context.text.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: c.subtleSurface,
                      color: c.primary,
                    ),
                  ),
                ],
              ),
      ),
      body: isDesktop
          ? _buildDesktopBody(context, exercice, progress)
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppBreakpoints.feedMaxWidth,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    child: _buildWidget(exercice),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildDesktopBody(
    BuildContext context,
    Exercice exercice,
    double progress,
  ) {
    final c = context.colors;
    final isEditor = exercice.type == TypeExercice.editeur;
    final cardContent = AnimatedSwitcher(
      duration: AppDurations.fast,
      child: KeyedSubtree(
        key: ValueKey('desk_ex_${exercice.id}'),
        child: _buildWidget(exercice),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Zone principale : carte QCM / Éditeur centrée ────────────────────
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(28, 28, 24, 48),
                child: isEditor
                    ? SizedBox(
                        height: math.max(
                          540,
                          MediaQuery.sizeOf(context).height - 160,
                        ),
                        child: AppCard(
                          padding: const EdgeInsets.all(24),
                          child: cardContent,
                        ),
                      )
                    : AppCard(
                        padding: const EdgeInsets.all(28),
                        child: cardContent,
                      ),
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit : Progression & Score ──────────────────────
        SizedBox(
          width: 300,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 28, 28, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t('exercise_ui.quiz_progress_title'),
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppBadge(
                        label: context.t('exercise_ui.exercise_progress', {
                          'current': '${_currentIndex + 1}',
                          'total': '${_exercices.length}',
                        }),
                        icon: Icons.quiz_rounded,
                        tone: AppSemanticTone.primary,
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: c.subtleSurface,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: c.subtleSurface,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              context.t('exercise_ui.current_score'),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$_score / ${_exercices.length}',
                              style: context.text.titleSmall?.copyWith(
                                color: c.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(_exercices.length, (i) {
                          final res = _results[i];
                          final isCurrent = i == _currentIndex;
                          final Color bg = res == true
                              ? c.success.withValues(alpha: 0.16)
                              : (res == false
                                    ? c.error.withValues(alpha: 0.16)
                                    : (isCurrent
                                          ? c.primaryContainer
                                          : c.subtleSurface));
                          final Color fg = res == true
                              ? c.success
                              : (res == false
                                    ? c.error
                                    : (isCurrent
                                          ? c.primary
                                          : c.textSecondary));
                          final Color borderCol = isCurrent
                              ? c.primary
                              : (res == true
                                    ? c.success.withValues(alpha: 0.4)
                                    : (res == false
                                          ? c.error.withValues(alpha: 0.4)
                                          : c.border));

                          return Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: borderCol,
                                width: isCurrent ? 1.8 : 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: res == true
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: fg,
                                  )
                                : (res == false
                                      ? Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                          color: fg,
                                        )
                                      : Text(
                                          '${i + 1}',
                                          style: context.text.labelSmall
                                              ?.copyWith(
                                                color: fg,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        )),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AppButton(
                  label: context.t('exercise_ui.review_lesson_btn'),
                  icon: Icons.menu_book_rounded,
                  variant: AppButtonVariant.outlined,
                  fullWidth: true,
                  onPressed: () =>
                      context.go('/cours/${widget.matiereId}/${widget.notionId}'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWidget(Exercice exercice) {
    // ValueKey: un State par exercice. Sans clé, Flutter réutilise le State du
    // QCM précédent (_hasValidated, _selectedIndex) → blocage et faux "clics".
    final key = ValueKey<String>(exercice.id);
    switch (exercice.type) {
      case TypeExercice.qro:
        return const SizedBox.shrink();
      case TypeExercice.editeur:
        return EditeurWidget(
          key: key,
          exercice: exercice,
          onValidate: _onValidate,
        );
      case TypeExercice.qcm:
        return QcmWidget(
          key: key,
          exercice: exercice,
          onValidate: _onValidate,
          questionNumber: _currentIndex + 1,
          totalQuestions: _exercices.length,
          courseObjectif: ModulesRegistry.getCourseObjectif(widget.matiereId),
        );
    }
  }
}
