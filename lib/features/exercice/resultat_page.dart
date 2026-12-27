import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:confetti/confetti.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/score.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/resultat_cache.dart';
import '../../core/widgets/app_button.dart';
import '../../modules/modules_registry.dart';

class ResultatPage extends StatefulWidget {
  final Score score;

  const ResultatPage({super.key, required this.score});

  @override
  State<ResultatPage> createState() => _ResultatPageState();
}

class _ResultatPageState extends State<ResultatPage> {
  late ConfettiController _confettiController;

  @override
  void initState() {
    super.initState();
    ResultatCache.lastScore = widget.score;
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    if (widget.score.pourcentage >= 80) {
      _confettiController.play();
    }

    // Actualiser immédiatement toutes les progressions locales sans attendre la sync distante
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ProgressionProvider>().loadAllProgressions();
      }
    });
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final String mention;
    final Color mentionColor;
    if (widget.score.pourcentage >= 80) {
      mention = context.t('exercise_ui.mention_excellent');
      mentionColor = c.success;
    } else if (widget.score.pourcentage >= 50) {
      mention = context.t('exercise_ui.mention_good');
      mentionColor = c.warning;
    } else {
      mention = context.t('exercise_ui.mention_review');
      mentionColor = c.error;
    }

    // Recherche de la leçon / notion suivante dans la matière
    final notions = ModulesRegistry.getNotions(widget.score.matiereId);
    final currentIndex = notions.indexWhere((n) => n.id == widget.score.notionId);
    final nextNotion = (currentIndex != -1 && currentIndex + 1 < notions.length)
        ? notions[currentIndex + 1]
        : null;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(context.t('exercise_ui.results_title'), style: context.text.titleLarge),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: context.t('lesson_ui.back_to_course'),
          onPressed: () => context.go('/cours/${widget.score.matiereId}'),
        ),
      ),
      body: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirectionality: BlastDirectionality.explosive,
              emissionFrequency: 0.05,
              numberOfParticles: 20,
              gravity: 0.1,
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 20,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      mention,
                      style: context.text.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: mentionColor,
                      ),
                    ),
                    const SizedBox(height: 28),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: 0,
                        end: widget.score.pourcentage / 100,
                      ),
                      duration: const Duration(seconds: 1),
                      builder: (context, value, child) {
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 150,
                              height: 150,
                              child: CircularProgressIndicator(
                                value: value,
                                strokeWidth: 12,
                                backgroundColor: c.subtleSurface,
                                color: mentionColor,
                              ),
                            ),
                            Text(
                              "${widget.score.score}/${widget.score.total}",
                              style: context.text.headlineLarge?.copyWith(
                                fontSize: 34,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 40),

                    // ─── 1. Leçon suivante (si disponible) ──────────────────────
                    if (nextNotion != null) ...[
                      AppButton(
                        label: context.t(
                          'lesson_ui.next_lesson_title',
                          {'title': nextNotion.titre},
                        ),
                        icon: Icons.arrow_forward_rounded,
                        fullWidth: true,
                        onPressed: () => context.go(
                          '/cours/${widget.score.matiereId}/${nextNotion.id}',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // ─── 2. Retour à la page du cours ──────────────────────────
                    AppButton(
                      label: context.t('lesson_ui.back_to_lessons_list'),
                      icon: Icons.menu_book_rounded,
                      variant: AppButtonVariant.outlined,
                      fullWidth: true,
                      onPressed: () =>
                          context.go('/cours/${widget.score.matiereId}'),
                    ),
                    const SizedBox(height: 16),

                    // ─── 3. Liens secondaires : Recommencer & Accueil ──────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () => context.pushReplacement(
                            '/exercice/${widget.score.matiereId}/${widget.score.notionId}/0',
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(context.t('exercise_ui.restart')),
                        ),
                        const SizedBox(width: 20),
                        TextButton.icon(
                          onPressed: () => context.go('/'),
                          icon: const Icon(Icons.dashboard_rounded, size: 18),
                          label: Text(context.t('exercise_ui.dashboard')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
