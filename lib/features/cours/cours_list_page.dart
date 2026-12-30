import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/matiere.dart';
import '../../core/models/notion.dart';
import '../../core/models/lecon.dart';
import '../../core/models/progression.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/pdf_export_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/utils/course_context_mapper.dart';
import '../../core/utils/error_formatter.dart';
import '../../core/widgets/app_button.dart';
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
      if (mounted) {
        context.read<ProgressionProvider>().loadProgression(widget.matiereId);
      }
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
    final isDesktop = context.isDesktop;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: isDesktop
                ? Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: matiere.couleur.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          matiere.icone,
                          color: matiere.couleur,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          matiere.nom,
                          style: context.text.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  )
                : Text(matiere.nom, style: context.text.titleLarge),
            leading: context.canPop()
                ? null
                : IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => context.go('/'),
                  ),
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            backgroundColor: c.background,
            bottom: isDesktop
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(1),
                    child: Divider(height: 1, color: c.divider),
                  )
                : null,
            actions: [
              // Bouton ampoule réutilisable pour revoir le tutoriel
              TutorialLightbulbButton(
                buttonKey: _keyTutorialBtn,
                tooltip: context.t('lesson_ui.course_guide_tooltip'),
                onTap: _startTutorial,
              ),
              if (!isDesktop) ...[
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
              ],
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: !isDesktop && hasTerminal
              ? FloatingActionButton.extended(
                  key: _keyTerminalFab,
                  onPressed: () => _openTerminal(context),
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
          body: isDesktop
              ? _buildDesktopBody(
                  context: context,
                  matiere: matiere,
                  notions: notions,
                  progProvider: progProvider,
                  hasTerminal: hasTerminal,
                )
              : _buildMobileBody(
                  context: context,
                  notions: notions,
                  progProvider: progProvider,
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

  Future<void> _openTerminal(BuildContext context) async {
    final ready = await promptExtensionDownload(
      context,
      'algo_interpreter',
      featureName: context.tRead('lesson_ui.terminal_feature_name'),
    );
    if (ready && context.mounted) {
      context.push('/terminal');
    }
  }

  ({
    Progression? prog,
    bool isUnlocked,
    bool isTermine,
    bool isEnCours,
    int pct,
  }) _computeChapterStatus(
    List<Notion> notions,
    int index,
    ProgressionProvider progProvider,
  ) {
    final notion = notions[index];
    final progs = progProvider.getProgressions(widget.matiereId);
    Progression? prog;
    try {
      if (progs.isNotEmpty) {
        prog = progs.firstWhere((p) => p.notionId == notion.id);
      }
    } catch (_) {}

    bool isUnlocked = false;
    if (prog?.statut == 'termine' || prog?.statut == 'en_cours') {
      isUnlocked = true;
    } else if (index == 0 || _isPreviousTermine(notions, index, progs)) {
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
      final totalEx = exList.isNotEmpty ? exList.length.toDouble() : 1.0;
      pct = ((prog.nbExercicesReussis / totalEx).clamp(0, 1) * 100).toInt();
    } else if (isTermine) {
      pct = 100;
    } else if (isEnCours) {
      pct = 50;
    }

    return (
      prog: prog,
      isUnlocked: isUnlocked,
      isTermine: isTermine,
      isEnCours: isEnCours,
      pct: pct,
    );
  }

  Widget _buildChapterCard({
    required BuildContext context,
    required List<Notion> notions,
    required int index,
    required ProgressionProvider progProvider,
    double bottomPadding = 8,
  }) {
    final c = context.colors;
    final notion = notions[index];
    final isFirst = index == 0;
    final status = _computeChapterStatus(notions, index, progProvider);
    final isUnlocked = status.isUnlocked;
    final isTermine = status.isTermine;
    final isEnCours = status.isEnCours;
    final pct = status.pct;
    final prog = status.prog;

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

    if (isTermine) {
      statusIcon = Icons.star_rounded;
      statusBoxColor = c.warning.withValues(alpha: 0.2);
    } else if (isEnCours || isUnlocked) {
      statusIcon = Icons.play_arrow_rounded;
      statusBoxColor = c.primaryContainer;
    }

    return Opacity(
      opacity: isUnlocked ? 1.0 : 0.6,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: AppCard(
          key: isFirst ? _keyFirstChapter : null,
          padding: EdgeInsets.zero,
          highlightColor: isEnCours ? c.primary : (isTermine ? c.success : null),
          onTap: () async {
            if (isUnlocked) {
              await context.push('/cours/${widget.matiereId}/${notion.id}');
              // Rafraîchir immédiatement le statut au retour
              if (context.mounted) {
                context.read<ProgressionProvider>().loadProgression(
                  widget.matiereId,
                );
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                          ).withValues(alpha: isUnlocked ? 0.13 : 0.07)
                        : statusBoxColor,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: notion.contexte != null && isUnlocked
                        ? Border.all(
                            color: CourseContextMapper.getColorForContext(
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
                              : (isUnlocked ? c.primary : c.textDisabled)),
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
                          color: isUnlocked ? c.textPrimary : c.textDisabled,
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
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                AppBadge(label: niveauLabel, tone: niveauTone),
                                if (isTermine)
                                  AppBadge(
                                    label: context.t('courses.completed'),
                                    icon: Icons.check_circle_rounded,
                                    tone: AppSemanticTone.success,
                                  )
                                else if (isEnCours)
                                  AppBadge(
                                    label: context.t('courses.in_progress'),
                                    icon: Icons.play_circle_filled_rounded,
                                    tone: AppSemanticTone.primary,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isUnlocked && (isTermine || isEnCours || pct > 0))
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    value: pct / 100,
                                    strokeWidth: 2,
                                    backgroundColor: c.border,
                                    color: isTermine ? c.success : c.primary,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '$pct%',
                                  style: context.text.bodySmall?.copyWith(
                                    fontSize: 11,
                                    color: isTermine ? c.success : c.primary,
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
  }

  Widget _buildObjectiveBadge(BuildContext context) {
    if (!ModulesRegistry.isCustomMatiere(widget.matiereId)) {
      return const SizedBox.shrink();
    }
    final obj = ModulesRegistry.getCourseObjectif(widget.matiereId);
    final (label, icon, tone) = switch (obj) {
      'revision' => (
        context.t('lesson_ui.mode_revision_badge'),
        Icons.bolt_rounded,
        AppSemanticTone.warning,
      ),
      'culture' => (
        context.t('lesson_ui.mode_culture_badge'),
        Icons.auto_stories_rounded,
        AppSemanticTone.info,
      ),
      _ => (
        context.t('lesson_ui.mode_comprehension_badge'),
        Icons.school_rounded,
        AppSemanticTone.primary,
      ),
    };
    return AppBadge(label: label, icon: icon, tone: tone);
  }

  Widget _buildMobileBody({
    required BuildContext context,
    required List<Notion> notions,
    required ProgressionProvider progProvider,
  }) {
    final isCustom = ModulesRegistry.isCustomMatiere(widget.matiereId);
    return LayoutBuilder(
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
          itemCount: notions.length + (isCustom ? 1 : 0),
          itemBuilder: (context, rawIndex) {
            if (isCustom && rawIndex == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _buildObjectiveBadge(context),
                ),
              );
            }
            final index = isCustom ? rawIndex - 1 : rawIndex;
            final notion = notions[index];
            Widget? sectionHeader;
            if (notion.section != null) {
              final isFirstOfSection =
                  index == 0 || notions[index - 1].section != notion.section;
              if (isFirstOfSection) {
                sectionHeader = AppSectionLabel(notion.section!);
              }
            }

            final card = _buildChapterCard(
              context: context,
              notions: notions,
              index: index,
              progProvider: progProvider,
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
    );
  }

  Widget _buildDesktopBody({
    required BuildContext context,
    required Matiere matiere,
    required List<Notion> notions,
    required ProgressionProvider progProvider,
    required bool hasTerminal,
  }) {
    final c = context.colors;

    int completedCount = 0;
    int startedCount = 0;
    Notion? nextChapter;
    for (var i = 0; i < notions.length; i++) {
      final st = _computeChapterStatus(notions, i, progProvider);
      if (st.isTermine) {
        completedCount++;
      } else if (st.isEnCours) {
        startedCount++;
        nextChapter ??= notions[i];
      } else if (st.isUnlocked) {
        nextChapter ??= notions[i];
      }
    }
    if (nextChapter == null && notions.isNotEmpty) {
      nextChapter = notions.first;
    }

    final totalCount = notions.length;
    final overallProgress = totalCount > 0 ? completedCount / totalCount : 0.0;
    final overallPct = (overallProgress * 100).round();
    final hasAnyProgress = completedCount > 0 || startedCount > 0;

    // Grouper les notions séquentiellement par section tout en conservant leur index global
    final sections = <({String? title, List<int> indices})>[];
    for (var i = 0; i < notions.length; i++) {
      final sec = notions[i].section;
      if (sections.isEmpty || sections.last.title != sec) {
        sections.add((title: sec, indices: [i]));
      } else {
        sections.last.indices.add(i);
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Zone principale : En-tête du cours + grille 2 colonnes ───────────
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final useTwoCols = constraints.maxWidth >= 680;
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(28, 24, 24, 48),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Carte héroïque de présentation du cours
                        AppCard(
                          padding: const EdgeInsets.all(22),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: matiere.couleur.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: matiere.couleur.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Icon(
                                  matiere.icone,
                                  color: matiere.couleur,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      matiere.nom,
                                      style: context.text.headlineMedium,
                                    ),
                                    if (matiere.description.trim().isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        matiere.description,
                                        style: context.text.bodyMedium?.copyWith(
                                          color: c.textSecondary,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 14),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (ModulesRegistry.isCustomMatiere(
                                          widget.matiereId,
                                        ))
                                          _buildObjectiveBadge(context),
                                        AppBadge(
                                          label: context.t(
                                            'lesson_ui.chapters_count',
                                            {'count': '$totalCount'},
                                          ),
                                          icon: Icons.menu_book_rounded,
                                          tone: AppSemanticTone.info,
                                        ),
                                        AppBadge(
                                          label: context.t(
                                            'lesson_ui.chapters_completed_ratio',
                                            {
                                              'done': '$completedCount',
                                              'total': '$totalCount',
                                            },
                                          ),
                                          icon: Icons.check_circle_rounded,
                                          tone: AppSemanticTone.success,
                                        ),
                                        AppBadge(
                                          label: '$overallPct%',
                                          icon: Icons.trending_up_rounded,
                                          tone: AppSemanticTone.primary,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Sections et grille de chapitres
                        for (final section in sections) ...[
                          if (section.title != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 4),
                              child: AppSectionLabel(section.title!),
                            )
                          else
                            const SizedBox(height: 8),
                          if (!useTwoCols)
                            for (final idx in section.indices)
                              _buildChapterCard(
                                context: context,
                                notions: notions,
                                index: idx,
                                progProvider: progProvider,
                                bottomPadding: 10,
                              )
                          else
                            for (var r = 0; r < section.indices.length; r += 2)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _buildChapterCard(
                                        context: context,
                                        notions: notions,
                                        index: section.indices[r],
                                        progProvider: progProvider,
                                        bottomPadding: 0,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    if (r + 1 < section.indices.length)
                                      Expanded(
                                        child: _buildChapterCard(
                                          context: context,
                                          notions: notions,
                                          index: section.indices[r + 1],
                                          progProvider: progProvider,
                                          bottomPadding: 0,
                                        ),
                                      )
                                    else
                                      const Expanded(child: SizedBox.shrink()),
                                  ],
                                ),
                              ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit collant : Progression & Actions ─────────────
        SizedBox(
          width: AppBreakpoints.rightPanelWidth,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 24, 28, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t('lesson_ui.course_progress'),
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$overallPct%',
                            style: context.text.headlineMedium?.copyWith(
                              color: overallPct >= 100 ? c.success : c.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              context.t(
                                'lesson_ui.chapters_completed_ratio',
                                {
                                  'done': '$completedCount',
                                  'total': '$totalCount',
                                },
                              ),
                              style: context.text.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: overallProgress.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: c.subtleSurface,
                          color: overallPct >= 100 ? c.success : c.primary,
                        ),
                      ),
                      if (nextChapter != null) ...[
                        const SizedBox(height: 16),
                        AppButton(
                          label: hasAnyProgress
                              ? context.t('lesson_ui.resume_chapter')
                              : context.t('lesson_ui.start_course'),
                          icon: Icons.play_arrow_rounded,
                          fullWidth: true,
                          onPressed: () async {
                            await context.push(
                              '/cours/${widget.matiereId}/${nextChapter!.id}',
                            );
                            if (context.mounted) {
                              context
                                  .read<ProgressionProvider>()
                                  .loadProgression(widget.matiereId);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.t('lesson_ui.course_actions'),
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        key: _keyPdfExport,
                        label: context.t('lesson_ui.download_pdf_btn'),
                        icon: Icons.picture_as_pdf_rounded,
                        variant: AppButtonVariant.tonal,
                        fullWidth: true,
                        onPressed: () => _exportCourseToPdf(
                          context,
                          widget.matiereId,
                          share: false,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AppButton(
                        key: _keySharePdf,
                        label: context.t('lesson_ui.share_pdf_btn'),
                        icon: Icons.share_rounded,
                        variant: AppButtonVariant.outlined,
                        fullWidth: true,
                        onPressed: () => _exportCourseToPdf(
                          context,
                          widget.matiereId,
                          share: true,
                        ),
                      ),
                      if (hasTerminal) ...[
                        const SizedBox(height: 10),
                        AppButton(
                          key: _keyTerminalFab,
                          label: context.t('lesson_ui.open_terminal_btn'),
                          icon: Icons.code_rounded,
                          variant: AppButtonVariant.primary,
                          fullWidth: true,
                          onPressed: () => _openTerminal(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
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
