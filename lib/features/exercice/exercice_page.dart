import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/exercice.dart';
import '../../core/models/score.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/database/database_helper.dart';
import '../../core/services/badge_service.dart';
import '../../modules/modules_registry.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/resultat_cache.dart';
import '../../app.dart';
import '../../core/widgets/app_empty_state.dart';
import 'widgets/qcm_widget.dart';
import 'widgets/editeur_widget.dart';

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
  late int _currentIndex;
  late int _score;

  @override
  void initState() {
    super.initState();
    _exercices = ModulesRegistry.getExercicesByNotion(
      widget.matiereId,
      widget.notionId,
    ).where((e) => e.type != TypeExercice.qro).toList();
    _currentIndex = widget.index.clamp(
      0,
      _exercices.isNotEmpty ? _exercices.length - 1 : 0,
    );
    _score = widget.currentScore;
  }

  void _onValidate(bool success) async {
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
          title: Text(context.t('courses.exercises'), style: context.text.titleLarge),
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

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: IconThemeData(color: c.textPrimary),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: context.t('lesson_ui.back_to_course'),
          onPressed: () => context.go('/cours/${widget.matiereId}'),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.t(
                'exercise_ui.exercise_progress',
                {
                  'current': '${_currentIndex + 1}',
                  'total': '${_exercices.length}',
                },
              ),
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
      body: SafeArea(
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
        return QcmWidget(key: key, exercice: exercice, onValidate: _onValidate);
    }
  }
}
