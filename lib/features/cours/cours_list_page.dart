import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/notion.dart';
import '../../core/models/lecon.dart';
import '../../core/models/progression.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/pdf_export_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/utils/course_context_mapper.dart';
import '../../core/utils/error_formatter.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/extension_download_dialog.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../../modules/modules_registry.dart';

class CoursListPage extends StatefulWidget {
  final String matiereId;

  const CoursListPage({super.key, required this.matiereId});

  @override
  State<CoursListPage> createState() => _CoursListPageState();
}

class _CoursListPageState extends State<CoursListPage> {
  final GlobalKey _keyFirstChapter = GlobalKey();
  final GlobalKey _keySharePdf = GlobalKey();
  final GlobalKey _keyPdfExport = GlobalKey();
  final GlobalKey _keyTerminalFab = GlobalKey();
  final GlobalKey _keyTutorialBtn = GlobalKey();

  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final should = await TutorialService.shouldShow('course_chapters');
      if (should && mounted) {
        setState(() => _showTutorial = true);
      }
    });
  }

  void _startTutorial() {
    TutorialService.reset('course_chapters').then((_) {
      if (mounted) setState(() => _showTutorial = true);
    });
  }

  List<TutorialStep> _buildTutorialSteps(bool hasTerminal) {
    return [
      TutorialStep(
        targetKey: _keyFirstChapter,
        category: context.tRead('lesson_ui.tut_chapters_cat'),
        icon: Icons.auto_stories_rounded,
        title: context.tRead('lesson_ui.tut_chapters_title'),
        description: context.tRead('lesson_ui.tut_chapters_desc'),
        highlights: [
          context.tRead('lesson_ui.tut_chapters_hl1'),
          context.tRead('lesson_ui.tut_chapters_hl2'),
        ],
        spotShape: SpotShape.roundedRect,
        spotRadius: 16,
        padding: const EdgeInsets.all(4),
      ),
      TutorialStep(
        targetKey: _keySharePdf,
        targetKey2: _keyPdfExport,
        category: context.tRead('lesson_ui.tut_pdf_cat'),
        icon: Icons.picture_as_pdf_rounded,
        title: context.tRead('lesson_ui.tut_pdf_title'),
        description: context.tRead('lesson_ui.tut_pdf_desc'),
        highlights: [
          context.tRead('lesson_ui.tut_pdf_hl1'),
          context.tRead('lesson_ui.tut_pdf_hl2'),
        ],
        spotShape: SpotShape.roundedRect,
        spotRadius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),
      if (hasTerminal)
        TutorialStep(
          targetKey: _keyTerminalFab,
          category: context.tRead('lesson_ui.tut_term_cat'),
          icon: Icons.code_rounded,
          title: context.tRead('lesson_ui.tut_term_title'),
          description: context.tRead('lesson_ui.tut_term_desc'),
          highlights: [
            context.tRead('lesson_ui.tut_term_hl1'),
            context.tRead('lesson_ui.tut_term_hl2'),
          ],
          spotShape: SpotShape.roundedRect,
          spotRadius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
      TutorialStep(
        targetKey: _keyTutorialBtn,
        category: context.tRead('lesson_ui.tut_help_cat'),
        icon: Icons.lightbulb_rounded,
        title: context.tRead('lesson_ui.tut_help_title'),
        description: context.tRead('lesson_ui.tut_help_desc'),
        highlights: [
          context.tRead('lesson_ui.tut_help_hl1'),
          context.tRead('lesson_ui.tut_help_hl2'),
        ],
        spotShape: SpotShape.circle,
        spotRadius: 22,
        padding: const EdgeInsets.all(4),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final matiere = ModulesRegistry.getMatiere(widget.matiereId);
    if (matiere == null) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: Text(context.t('common.error'), style: context.text.titleLarge),
          backgroundColor: c.background,
        ),
        body: AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: context.t('lesson_ui.course_not_found'),
          subtitle: context.t('lesson_ui.course_unavailable'),
        ),
      );
    }
    final notions = ModulesRegistry.getNotions(widget.matiereId);
    final progProvider = context.watch<ProgressionProvider>();
    final hasTerminal = ModulesRegistry.hasTerminal(widget.matiereId);

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: Text(matiere.nom, style: context.text.titleLarge),
            leading: context.canPop()
                ? null
                : IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => context.go('/'),
                  ),
            elevation: 0,
            backgroundColor: c.background,
            actions: [
              // Bouton ampoule réutilisable pour revoir le tutoriel
              TutorialLightbulbButton(
                buttonKey: _keyTutorialBtn,
                tooltip: context.t('lesson_ui.course_guide_tooltip'),
                onTap: _startTutorial,
              ),
              // Bouton de partage (partager le cours en PDF)
              IconButton(
                key: _keySharePdf,
                icon: const Icon(Icons.share_rounded, size: 20),
                tooltip: context.t('lesson_ui.share_course_tooltip'),
                onPressed: () =>
                    _exportCourseToPdf(context, widget.matiereId, share: true),
              ),
              // Bouton de téléchargement du PDF
              IconButton(
                key: _keyPdfExport,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                tooltip: context.t('lesson_ui.download_pdf_tooltip'),
                onPressed: () =>
                    _exportCourseToPdf(context, widget.matiereId, share: false),
              ),
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: hasTerminal
              ? FloatingActionButton.extended(
                  key: _keyTerminalFab,
                  onPressed: () async {
                    final ready = await promptExtensionDownload(
                      context,
                      'algo_interpreter',
                      featureName: context.tRead('lesson_ui.terminal_feature_name'),
                    );
                    if (ready && context.mounted) {
                      context.push('/terminal');
                    }
                  },
                  icon: const Icon(Icons.code_rounded),
                  label: Text(
                    context.t('lesson_ui.terminal_label'),
                    style: context.text.labelLarge?.copyWith(
                      color: c.onPrimary,
                    ),
                  ),
                  backgroundColor: c.primary,
                  foregroundColor: c.onPrimary,
                  elevation: 4,
                )
              : null,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final hPad = w > AppBreakpoints.largeDesktop
                  ? w * 0.12
                  : w > 800
                  ? w * 0.07
                  : 20.0;

              return ListView.builder(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 14),
                physics: const BouncingScrollPhysics(),
                itemCount: notions.length,
                itemBuilder: (context, index) {
                  final notion = notions[index];
                  final isFirst = index == 0;

                  // Affichage du header de section si la section change
                  Widget? sectionHeader;
                  if (notion.section != null) {
                    bool isFirstOfSection =
                        index == 0 ||
                        notions[index - 1].section != notion.section;
                    if (isFirstOfSection) {
                      sectionHeader = AppSectionLabel(notion.section!);
                    }
                  }

                  Progression? prog;
                  try {
                    final progs = progProvider.getProgressions(
                      widget.matiereId,
                    );
                    if (progs.isNotEmpty) {
                      prog = progs.firstWhere((p) => p.notionId == notion.id);
                    }
                  } catch (_) {}

                  final niveauLabel = notion.niveau == NiveauNotion.debutant
                      ? context.t('lesson_ui.level_beginner')
                      : (notion.niveau == NiveauNotion.intermediaire
                            ? context.t('lesson_ui.level_intermediate')
                            : context.t('lesson_ui.level_advanced'));
                  final niveauTone = notion.niveau == NiveauNotion.debutant
                      ? AppSemanticTone.success
                      : (notion.niveau == NiveauNotion.intermediaire
                            ? AppSemanticTone.warning
                            : AppSemanticTone.error);

                  IconData statusIcon = Icons.lock_outline;
                  Color statusBoxColor = c.subtleSurface;
                  bool isUnlocked = false;

                  if (prog?.statut == 'termine') {
                    statusIcon = Icons.star_rounded;
                    statusBoxColor = c.warning.withValues(alpha: 0.2);
                    isUnlocked = true;
                  } else if (prog?.statut == 'en_cours') {
                    statusIcon = Icons.play_arrow_rounded;
                    statusBoxColor = c.primaryContainer;
                    isUnlocked = true;
                  } else if (index == 0 ||
                      _isPreviousTermine(
                        notions,
                        index,
                        progProvider.getProgressions(widget.matiereId),
                      )) {
                    statusIcon = Icons.play_arrow_rounded;
                    statusBoxColor = c.primaryContainer;
                    isUnlocked = true;
                  }

                  final isTermine = prog?.statut == 'termine';
                  final isEnCours = prog?.statut == 'en_cours';

                  int pct = 0;
                  if (prog != null && prog.nbExercicesTotal > 0) {
                    final exList = ModulesRegistry.getExercicesByNotion(
                      widget.matiereId,
                      notion.id,
                    );
                    final totalEx = exList.isNotEmpty
                        ? exList.length.toDouble()
                        : 1.0;
                    pct =
                        ((prog.nbExercicesReussis / totalEx).clamp(0, 1) * 100)
                            .toInt();
                  } else if (isTermine) {
                    pct = 100;
                  } else if (isEnCours) {
                    pct = 50;
                  }

                  final card = Opacity(
                    opacity: isUnlocked ? 1.0 : 0.6,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        key: isFirst ? _keyFirstChapter : null,
                        padding: EdgeInsets.zero,
                        highlightColor: isEnCours
                            ? c.primary
                            : (isTermine ? c.success : null),
                        onTap: () async {
                          if (isUnlocked) {
                            await context.push(
                              '/cours/${widget.matiereId}/${notion.id}',
                            );
                            // Rafraîchir immédiatement le statut au retour
                            if (context.mounted) {
                              context
                                  .read<ProgressionProvider>()
                                  .loadProgression(widget.matiereId);
                            }
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  context.tRead('lesson_ui.complete_previous_first'),
                                ),
                              ),
                            );
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: notion.contexte != null
                                      ? CourseContextMapper.getColorForContext(
                                          notion.contexte,
                                        ).withValues(
                                          alpha: isUnlocked ? 0.13 : 0.07,
                                        )
                                      : statusBoxColor,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.chip,
                                  ),
                                  border: notion.contexte != null && isUnlocked
                                      ? Border.all(
                                          color:
                                              CourseContextMapper.getColorForContext(
                                                notion.contexte,
                                              ).withValues(alpha: 0.25),
                                          width: 1,
                                        )
                                      : null,
                                ),
                                child: Icon(
                                  statusIcon,
                                  color: notion.contexte != null
                                      ? CourseContextMapper.getColorForContext(
                                          notion.contexte,
                                        )
                                      : (prog?.statut == 'termine'
                                            ? c.warning
                                            : (isUnlocked
                                                  ? c.primary
                                                  : c.textDisabled)),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      notion.titre,
                                      style: context.text.titleSmall?.copyWith(
                                        fontSize: 14.5,
                                        color: isUnlocked
                                            ? c.textPrimary
                                            : c.textDisabled,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      notion.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall,
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        AppBadge(
                                          label: niveauLabel,
                                          tone: niveauTone,
                                        ),
                                        if (isTermine) ...[
                                          const SizedBox(width: 6),
                                          AppBadge(
                                            label: context.t('courses.completed'),
                                            icon: Icons.check_circle_rounded,
                                            tone: AppSemanticTone.success,
                                          ),
                                        ] else if (isEnCours) ...[
                                          const SizedBox(width: 6),
                                          AppBadge(
                                            label: context.t('courses.in_progress'),
                                            icon: Icons
                                                .play_circle_filled_rounded,
                                            tone: AppSemanticTone.primary,
                                          ),
                                        ],
                                        const Spacer(),
                                        if (isUnlocked &&
                                            (isTermine || isEnCours || pct > 0))
                                          Row(
                                            children: [
                                              SizedBox(
                                                width: 13,
                                                height: 13,
                                                child:
                                                    CircularProgressIndicator(
                                                      value: pct / 100,
                                                      strokeWidth: 2,
                                                      backgroundColor: c.border,
                                                      color: isTermine
                                                          ? c.success
                                                          : c.primary,
                                                    ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                '$pct%',
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                      fontSize: 11,
                                                      color: isTermine
                                                          ? c.success
                                                          : c.primary,
                                                    ),
                                              ),
                                            ],
                                          )
                                        else if (!isUnlocked)
                                          Icon(
                                            Icons.lock_outline_rounded,
                                            size: 14,
                                            color: c.textDisabled,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: isUnlocked ? c.primary : c.textDisabled,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );

                  if (sectionHeader != null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [sectionHeader, card],
                    );
                  }
                  return card;
                },
              );
            },
          ),
        ),
        if (_showTutorial)
          TutorialOverlay(
            tutorialId: 'course_chapters',
            steps: _buildTutorialSteps(hasTerminal),
            onDone: () => setState(() => _showTutorial = false),
          ),
      ],
    );
  }

  bool _isPreviousTermine(
    List<Notion> notions,
    int currentIndex,
    List<Progression> progs,
  ) {
    if (currentIndex == 0) return true;
    final prevId = notions[currentIndex - 1].id;
    try {
      if (progs.isEmpty) return false;
      final p = progs.firstWhere((element) => element.notionId == prevId);
      return p.statut == 'termine';
    } catch (_) {
      return false;
    }
  }

  Future<void> _exportCourseToPdf(
    BuildContext context,
    String matiereId, {
    required bool share,
  }) async {
    final matiere = ModulesRegistry.getMatiere(matiereId);
    if (matiere == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tRead('lesson_ui.course_not_found'))),
        );
      }
      return;
    }
    final notions = ModulesRegistry.getNotions(matiereId);

    // Récupérer toutes les leçons pour ces notions
    final List<Lecon> lecons = [];
    for (final notion in notions) {
      lecons.addAll(ModulesRegistry.getLeconsByNotion(matiereId, notion.id));
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final savedPath = await PdfExportService.exportCourseToPdf(
        matiere: matiere,
        notions: notions,
        lecons: lecons,
        share: share,
      );
      if (context.mounted) {
        Navigator.pop(context);

        String message = share
            ? context.tRead('lesson_ui.share_launched')
            : context.tRead('lesson_ui.pdf_saved');
        if (!share && savedPath != null) {
          final name = savedPath.split('/').last;
          message = context.tRead('lesson_ui.downloaded_file', {'name': name});
        }

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(formatUserError(e))));
      }
    }
  }
}
