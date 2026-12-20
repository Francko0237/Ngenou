import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/lecon.dart';
import '../../core/models/notion.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/ai_tutor_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/utils/lesson_content_parser.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../../modules/modules_registry.dart';
import '../../core/widgets/extension_download_dialog.dart';
import '../course_builder/course_studio_page.dart';
import 'widgets/ai_tutor_chat_sheet.dart';
import 'widgets/lesson_section_card.dart';

class LeconPage extends StatefulWidget {
  final String matiereId;
  final String notionId;
  final bool openChat;

  const LeconPage({
    super.key,
    required this.matiereId,
    required this.notionId,
    this.openChat = false,
  });

  @override
  State<LeconPage> createState() => _LeconPageState();
}

class _LeconPageState extends State<LeconPage> {
  late List<Lecon> lecons;
  late List<List<LessonSection>> sectionsPerLesson;
  late String? notionContexte;

  int _lessonIndex = 0;
  int _sectionIndex = 0;
  final PageController _sectionController = PageController();

  // ── Clés de cible pour le tutoriel ────────────────────────────────────────
  final GlobalKey _progressBarKey = GlobalKey();
  final GlobalKey _aiTutorKey = GlobalKey();
  final GlobalKey _contentKey = GlobalKey();
  final GlobalKey _nextBtnKey = GlobalKey();

  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    lecons = ModulesRegistry.getLeconsByNotion(
      widget.matiereId,
      widget.notionId,
    );
    final notions = ModulesRegistry.getNotions(widget.matiereId);
    notionContexte = widget.matiereId == 'algo'
        ? 'code'
        : notions
              .where((n) => n.id == widget.notionId)
              .map((n) => n.contexte)
              .firstOrNull;

    sectionsPerLesson = lecons
        .map(
          (l) => LessonContentParser.parse(l.contenu, fallbackTitle: l.titre),
        )
        .toList();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ProgressionProvider>().markNotionInProgress(
          widget.matiereId,
          widget.notionId,
        );
      }
      if (widget.openChat) {
        _openAiTutor();
      }
      _checkTutorial();
    });
  }

  Future<void> _checkTutorial() async {
    final show = await TutorialService.shouldShow('lecon_page');
    if (show && mounted) setState(() => _showTutorial = true);
  }

  void _dismissTutorial() {
    if (mounted) setState(() => _showTutorial = false);
  }

  @override
  void dispose() {
    _sectionController.dispose();
    super.dispose();
  }

  List<LessonSection> get _currentSections => sectionsPerLesson[_lessonIndex];
  Lecon get _currentLecon => lecons[_lessonIndex];
  bool get _isLastSection => _sectionIndex >= _currentSections.length - 1;
  bool get _isLastLesson => _lessonIndex >= lecons.length - 1;
  bool get _isFirstSection => _sectionIndex == 0;
  bool get _isFirstLesson => _lessonIndex == 0;

  int get _totalConcepts =>
      sectionsPerLesson.fold(0, (sum, s) => sum + s.length);

  int get _currentConceptOffset {
    var offset = 0;
    for (var i = 0; i < _lessonIndex; i++) {
      offset += sectionsPerLesson[i].length;
    }
    return offset + _sectionIndex + 1;
  }

  void _goToSection(int index, {bool animate = true}) {
    final clamped = index.clamp(0, _currentSections.length - 1);
    setState(() => _sectionIndex = clamped);
    if (_sectionController.hasClients) {
      if (animate) {
        _sectionController.animateToPage(
          clamped,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      } else {
        _sectionController.jumpToPage(clamped);
      }
    }
  }

  void _goToLesson(int lessonIndex, {int? sectionIndex}) {
    setState(() {
      _lessonIndex = lessonIndex.clamp(0, lecons.length - 1);
      _sectionIndex = sectionIndex ?? 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sectionController.hasClients) {
        _sectionController.jumpToPage(_sectionIndex);
      }
    });
  }

  void _showExplicationDialog(Lecon lecon, VoidCallback onPass) {
    if (lecon.explicationDetaillee == null) {
      onPass();
      return;
    }

    final c = context.colors;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: Row(
          children: [
            Icon(Icons.lightbulb_outline, color: c.warning, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tRead('lesson_ui.go_deeper_title'),
                style: context.text.titleLarge,
              ),
            ),
          ],
        ),
        content: Text(
          context.tRead('lesson_ui.go_deeper_body'),
          style: context.text.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              onPass();
            },
            child: Text(
              context.tRead('lesson_ui.already_understood'),
              style: context.text.labelLarge?.copyWith(color: c.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _showDetailleeContent(lecon.explicationDetaillee!, onPass);
            },
            child: Text(
              context.tRead('lesson_ui.explain_me'),
              style: context.text.labelLarge?.copyWith(color: c.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

  void _showDetailleeContent(String explication, VoidCallback onPass) {
    final c = context.colors;

    showAppModalBottomSheet(
      context: context,
      builder: (_) => AppBottomSheet(
        title: context.tRead('lesson_ui.simplified_explanation'),
        heightFactor: 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.psychology, color: c.primary, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tRead('lesson_ui.simplified_explanation'),
                      style: context.text.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Text(
                    explication,
                    style: context.text.bodyLarge?.copyWith(
                      height: 1.6,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: context.tRead('lesson_ui.got_it_continue'),
                fullWidth: true,
                onPressed: () {
                  Navigator.pop(context);
                  onPass();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handlePrevious() {
    if (!_isFirstSection) {
      _goToSection(_sectionIndex - 1);
    } else if (!_isFirstLesson) {
      final prevLesson = _lessonIndex - 1;
      final lastSection = sectionsPerLesson[prevLesson].length - 1;
      _goToLesson(prevLesson, sectionIndex: lastSection);
    }
  }

  void _handleNext() {
    Future<void> advance() async {
      if (!_isLastSection) {
        _goToSection(_sectionIndex + 1);
      } else if (!_isLastLesson) {
        _goToLesson(_lessonIndex + 1);
      } else {
        // Fin de toutes les leçons de la notion :
        // Marquer la notion comme complétée (100% sans forcer les exercices)
        if (context.mounted) {
          await context.read<ProgressionProvider>().markNotionCompleted(
            widget.matiereId,
            widget.notionId,
          );
        }
        if (context.mounted) _showNotionCompletionSheet();
      }
    }

    if (_isLastSection) {
      _showExplicationDialog(_currentLecon, () => advance());
    } else {
      advance();
    }
  }

  void _showNotionCompletionSheet() {
    final c = context.colors;
    final notions = ModulesRegistry.getNotions(widget.matiereId);
    final currentIndex = notions.indexWhere((n) => n.id == widget.notionId);
    final Notion? nextNotion =
        (currentIndex >= 0 && currentIndex < notions.length - 1)
        ? notions[currentIndex + 1]
        : null;
    final exercices = ModulesRegistry.getExercicesByNotion(
      widget.matiereId,
      widget.notionId,
    );

    showAppModalBottomSheet(
      context: context,
      builder: (sheetCtx) => AppBottomSheet(
        title: context.tRead('lesson_ui.lesson_completed_title'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Trophée ──
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: AppBrandPalette.progressionGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: c.warning.withValues(alpha: 0.35),
                      blurRadius: 20,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.star_rounded,
                  color: AppBrandPalette.onGradient,
                  size: 48,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                context.tRead('lesson_ui.lesson_completed_title'),
                style: context.text.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                exercices.isNotEmpty
                    ? context.tRead('lesson_ui.lesson_done_with_exos')
                    : (nextNotion != null
                          ? context.tRead('lesson_ui.lesson_done_next')
                          : context.tRead('lesson_ui.lesson_done_all')),
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  height: 1.4,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              // ── 1. Bouton Exercices (si existants) ──────────────────────
              if (exercices.isNotEmpty) ...[
                AppButton(
                  label: context.tRead(
                    'lesson_ui.practice_exercises_count',
                    {'count': '${exercices.length}'},
                  ),
                  icon: Icons.quiz_rounded,
                  fullWidth: true,
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    context.pushReplacement(
                      '/exercice/${widget.matiereId}/${widget.notionId}/0',
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              // ── 2. Bouton Leçon suivante (si existante) ─────────────────
              if (nextNotion != null) ...[
                AppButton(
                  label: context.tRead(
                    'lesson_ui.next_lesson_title',
                    {'title': nextNotion.titre},
                  ),
                  icon: Icons.arrow_forward_rounded,
                  variant: AppButtonVariant.tonal,
                  fullWidth: true,
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    context.pushReplacement(
                      '/cours/${widget.matiereId}/${nextNotion.id}',
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              // ── 3. Bouton Retour au cours ──────────────────────────────
              AppButton(
                label: context.tRead('lesson_ui.back_to_lessons_list'),
                icon: Icons.menu_book_rounded,
                variant: AppButtonVariant.outlined,
                fullWidth: true,
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  context.go('/cours/${widget.matiereId}');
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              // ── 4. Revoir la leçon ────────────────────────────────────
              TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.tRead('lesson_ui.review_from_start')),
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  _goToLesson(0, sectionIndex: 0);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openStudio() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CourseStudioPage(matiereId: widget.matiereId),
        fullscreenDialog: true,
      ),
    ).then((_) {
      // Reload lesson list after possible edits
      if (mounted) {
        setState(() {
          lecons = ModulesRegistry.getLeconsByNotion(
            widget.matiereId,
            widget.notionId,
          );
          sectionsPerLesson = lecons
              .map(
                (l) => LessonContentParser.parse(
                  l.contenu,
                  fallbackTitle: l.titre,
                ),
              )
              .toList();
        });
      }
    });
  }

  void _openAiTutor() {
    // Récupère le nom de la matière et de la notion pour le contexte
    final matieres = ModulesRegistry.matieres;
    final matiere = matieres.where((m) => m.id == widget.matiereId).firstOrNull;
    final notions = ModulesRegistry.getNotions(widget.matiereId);
    final notion = notions.where((n) => n.id == widget.notionId).firstOrNull;

    final currentSection = _currentSections.isNotEmpty
        ? _currentSections[_sectionIndex]
        : null;

    final lessonCtx = LessonContext(
      matiereNom: matiere?.nom ?? widget.matiereId,
      notionNom: notion?.titre ?? widget.notionId,
      sectionTitre: currentSection?.title ?? _currentLecon.titre,
      sectionContenu: currentSection?.bodyText ?? _currentLecon.contenu,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: true,
      builder: (_) => AiTutorChatSheet(
        lessonContext: lessonCtx,
        historyKey: '${widget.matiereId}_${widget.notionId}',
      ),
    );
  }

  List<TutorialStep> _buildTutorialSteps() {
    return [
      TutorialStep(
        targetKey: _progressBarKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        category: context.tRead('lesson_ui.ltut_prog_cat'),
        icon: Icons.timeline_rounded,
        title: context.tRead('lesson_ui.ltut_prog_title'),
        description: context.tRead('lesson_ui.ltut_prog_desc'),
        highlights: [
          context.tRead('lesson_ui.ltut_prog_hl1'),
          context.tRead('lesson_ui.ltut_prog_hl2'),
          context.tRead('lesson_ui.ltut_prog_hl3'),
        ],
      ),
      TutorialStep(
        targetKey: _aiTutorKey,
        spotShape: SpotShape.circle,
        spotRadius: 30,
        category: context.tRead('lesson_ui.ltut_ai_cat'),
        icon: Icons.psychology_rounded,
        title: context.tRead('lesson_ui.ltut_ai_title'),
        description: context.tRead('lesson_ui.ltut_ai_desc'),
        highlights: [
          context.tRead('lesson_ui.ltut_ai_hl1'),
          context.tRead('lesson_ui.ltut_ai_hl2'),
          context.tRead('lesson_ui.ltut_ai_hl3'),
        ],
      ),
      TutorialStep(
        targetKey: _contentKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(12),
        category: context.tRead('lesson_ui.ltut_content_cat'),
        icon: Icons.menu_book_rounded,
        title: context.tRead('lesson_ui.ltut_content_title'),
        description: context.tRead('lesson_ui.ltut_content_desc'),
        highlights: [
          context.tRead('lesson_ui.ltut_content_hl1'),
          context.tRead('lesson_ui.ltut_content_hl2'),
          context.tRead('lesson_ui.ltut_content_hl3'),
        ],
      ),
      TutorialStep(
        targetKey: _nextBtnKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        category: context.tRead('lesson_ui.ltut_nav_cat'),
        icon: Icons.arrow_forward_rounded,
        title: context.tRead('lesson_ui.ltut_nav_title'),
        description: context.tRead('lesson_ui.ltut_nav_desc'),
        highlights: [
          context.tRead('lesson_ui.ltut_nav_hl1'),
          context.tRead('lesson_ui.ltut_nav_hl2'),
          context.tRead('lesson_ui.ltut_nav_hl3'),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = c.primary;

    if (lecons.isEmpty) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: Text(context.t('common.error'), style: context.text.titleLarge),
          backgroundColor: c.background,
        ),
        body: Center(
          child: Text(
            context.t('lesson_ui.no_lesson_found'),
            style: context.text.bodyMedium,
          ),
        ),
      );
    }

    final combinedProgress = (_currentConceptOffset) / _totalConcepts;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            elevation: 0,
            backgroundColor: c.background,
            iconTheme: IconThemeData(color: c.textPrimary),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: context.t('lesson_ui.back_to_course'),
              onPressed: () => context.go('/cours/${widget.matiereId}'),
            ),
            title: Row(
              children: [
                // Anneau circulaire moderne avec pourcentage
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(
                        value: combinedProgress.clamp(0.0, 1.0),
                        strokeWidth: 3.5,
                        backgroundColor: c.border,
                        color: primary,
                      ),
                    ),
                    Text(
                      '${(combinedProgress * 100).toInt()}%',
                      style: context.text.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _currentLecon.titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        lecons.length > 1
                            ? context.t(
                                'lesson_ui.lesson_and_concept',
                                {
                                  'lesson': '${_lessonIndex + 1}',
                                  'totalLessons': '${lecons.length}',
                                  'concept': '${_sectionIndex + 1}',
                                  'totalConcepts': '${_currentSections.length}',
                                },
                              )
                            : context.t(
                                'lesson_ui.concept_of',
                                {
                                  'current': '${_sectionIndex + 1}',
                                  'total': '${_currentSections.length}',
                                },
                              ),
                        style: context.text.bodySmall?.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              // ── Studio crayon (cours personnalisé uniquement) ─────────────
              if (context.read<CustomCoursesProvider>().isCustomMatiere(
                widget.matiereId,
              ))
                IconButton(
                  icon: const Icon(Icons.edit_note_rounded),
                  tooltip: context.t('lesson_ui.open_in_studio'),
                  onPressed: _openStudio,
                ),
              // ── Bulle tuteur IA ────────────────────────────────────────────
              Padding(
                key: _aiTutorKey,
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: _openAiTutor,
                  child: Container(
                    width: 45,
                    height: 45,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppBrandPalette.coursAccent.withValues(
                            alpha: 0.3,
                          ),
                          blurRadius: 8,
                          offset: const Offset(-1, 2),
                        ),
                        BoxShadow(
                          color: AppBrandPalette.progressionAccent.withValues(
                            alpha: 0.2,
                          ),
                          blurRadius: 8,
                          offset: const Offset(1, 2),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/file_00000000a65471f48ca3e95692844cfe.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.matiereId == 'algo')
                IconButton(
                  icon: const Icon(Icons.code),
                  tooltip: context.t('lesson_ui.open_terminal'),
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
                ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Barre de progression interactive par étapes ─────────────
              if (_currentSections.isNotEmpty)
                Padding(
                  key: _progressBarKey,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: c.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadius.bubble),
                      boxShadow: AppShadows.cardLight(),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Sélecteur de leçons (si la notion contient plusieurs leçons)
                        if (lecons.length > 1) ...[
                          Row(
                            children: [
                              for (var l = 0; l < lecons.length; l++) ...[
                                if (l > 0) const SizedBox(width: 8),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _goToLesson(l),
                                    borderRadius: BorderRadius.circular(10),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 250,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: l == _lessonIndex
                                            ? primary.withValues(
                                                alpha: isDark ? 0.25 : 0.12,
                                              )
                                            : c.subtleSurface,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: l == _lessonIndex
                                              ? primary
                                              : c.border,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (l < _lessonIndex) ...[
                                              Icon(
                                                Icons.check_circle_rounded,
                                                size: 14,
                                                color: primary,
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Text(
                                              context.t('lesson_ui.lesson_n', {'n': '${l + 1}'}),
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                    fontWeight:
                                                        l == _lessonIndex
                                                        ? FontWeight.bold
                                                        : FontWeight.w500,
                                                    color: l == _lessonIndex
                                                        ? primary
                                                        : c.textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],

                        // Capsules interactives des concepts
                        Row(
                          children: [
                            for (
                              var i = 0;
                              i < _currentSections.length;
                              i++
                            ) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                flex: i == _sectionIndex ? 3 : 1,
                                child: InkWell(
                                  onTap: () => _goToSection(i),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.chip,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    curve: Curves.easeInOut,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 7,
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: i < _sectionIndex
                                          ? primary.withValues(
                                              alpha: isDark ? 0.35 : 0.18,
                                            )
                                          : (i == _sectionIndex
                                                ? primary
                                                : c.subtleSurface),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.chip,
                                      ),
                                      boxShadow: i == _sectionIndex
                                          ? [
                                              BoxShadow(
                                                color: primary.withValues(
                                                  alpha: 0.35,
                                                ),
                                                blurRadius: 6,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        if (i < _sectionIndex)
                                          Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: c.onPrimary,
                                          )
                                        else if (i == _sectionIndex) ...[
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: c.onPrimary,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              context.t('lesson_ui.concept_n', {'n': '${i + 1}'}),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.text.labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: c.onPrimary,
                                                  ),
                                            ),
                                          ),
                                        ] else
                                          Text(
                                            '${i + 1}',
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: c.textSecondary,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // PageView vertical pour lire les concepts
              Expanded(
                key: _contentKey,
                child: PageView.builder(
                  key: ValueKey('lesson_$_lessonIndex'),
                  controller: _sectionController,
                  scrollDirection: Axis.vertical,
                  physics: const PageScrollPhysics(),
                  onPageChanged: (index) =>
                      setState(() => _sectionIndex = index),
                  itemCount: _currentSections.length,
                  itemBuilder: (context, index) {
                    return LessonSectionCard(
                      key: ValueKey('${_lessonIndex}_$index'),
                      section: _currentSections[index],
                      contexte: notionContexte,
                      isActive: index == _sectionIndex,
                    );
                  },
                ),
              ),
              if (_currentSections.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Center(
                    child: Text(
                      context.t('lesson_ui.swipe_hint'),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom > 0 ? 8 : 0,
            ),
            child: Container(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 14,
                bottom: 14 + MediaQuery.of(context).viewInsets.bottom,
              ),
              decoration: BoxDecoration(
                color: c.cardSurface,
                boxShadow: AppShadows.bottomNav(isDark: isDark),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (!_isFirstSection || !_isFirstLesson)
                    AppButton(
                      label: context.t('lesson_ui.previous'),
                      icon: Icons.arrow_back_rounded,
                      variant: AppButtonVariant.text,
                      onPressed: _handlePrevious,
                    )
                  else
                    const SizedBox.shrink(),
                  AppButton(
                    key: _nextBtnKey,
                    label: !_isLastSection
                        ? context.t('lesson_ui.next_concept')
                        : (_isLastLesson
                              ? context.t('lesson_ui.finish_lesson')
                              : context.t('lesson_ui.next_lesson')),
                    icon: _isLastSection && _isLastLesson
                        ? Icons.check_circle_outline_rounded
                        : Icons.arrow_forward_rounded,
                    onPressed: _handleNext,
                  ),
                ],
              ),
            ),
          ),
        ),
        // ── Tutoriel interactif ────────────────────────────────────────────────
        if (_showTutorial)
          TutorialOverlay(
            tutorialId: 'lecon_page',
            steps: _buildTutorialSteps(),
            onDone: _dismissTutorial,
          ),
      ],
    );
  }
}
