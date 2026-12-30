import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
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
import '../../core/utils/lesson_block_mapper.dart';
import '../../core/utils/lesson_content_parser.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../../modules/modules_registry.dart';
import '../../core/widgets/extension_download_dialog.dart';
import '../course_builder/course_studio_page.dart';
import 'widgets/ai_tutor_chat_sheet.dart';
import 'widgets/lesson_section_card.dart';
import 'widgets/revision_flashcards_view.dart';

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
  late String _courseObjectif;
  bool _flashcardsMode = false;

  int _lessonIndex = 0;
  int _sectionIndex = 0;
  final PageController _sectionController = PageController();
  final ScrollController _desktopCardScrollCtrl = ScrollController();
  DateTime? _lastWheelNavTime;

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
    _courseObjectif = ModulesRegistry.getCourseObjectif(widget.matiereId);
    _flashcardsMode = _courseObjectif == 'revision';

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
    _desktopCardScrollCtrl.dispose();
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_desktopCardScrollCtrl.hasClients) {
        _desktopCardScrollCtrl.jumpTo(0);
      }
    });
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
      if (_desktopCardScrollCtrl.hasClients) {
        _desktopCardScrollCtrl.jumpTo(0);
      }
    });
  }

  void _handleDesktopWheel(PointerSignalEvent event) {
    if (_showTutorial || event is! PointerScrollEvent) return;
    final now = DateTime.now();
    if (_lastWheelNavTime != null &&
        now.difference(_lastWheelNavTime!) < const Duration(milliseconds: 450)) {
      return;
    }

    final dy = event.scrollDelta.dy;
    final dx = event.scrollDelta.dx;

    // Navigation horizontale par molette / trackpad
    if (dx.abs() >= 20 && dy.abs() < 12) {
      if (dx > 0) {
        _lastWheelNavTime = now;
        _handleNext();
      } else if (!_isFirstSection || !_isFirstLesson) {
        _lastWheelNavTime = now;
        _handlePrevious();
      }
      return;
    }

    // Navigation verticale intelligente : ne change de concept que si on est
    // déjà en haut (pour reculer) ou en bas (pour avancer) du contenu.
    if (dy.abs() < 12) return;
    final hasScroll = _desktopCardScrollCtrl.hasClients;
    final maxExtent = hasScroll
        ? _desktopCardScrollCtrl.position.maxScrollExtent
        : 0.0;
    final pixels = hasScroll ? _desktopCardScrollCtrl.position.pixels : 0.0;

    if (dy > 0) {
      if (!hasScroll || maxExtent <= 2 || pixels >= maxExtent - 4) {
        _lastWheelNavTime = now;
        _handleNext();
      }
    } else {
      if ((!hasScroll || maxExtent <= 2 || pixels <= 4) &&
          (!_isFirstSection || !_isFirstLesson)) {
        _lastWheelNavTime = now;
        _handlePrevious();
      }
    }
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
      if (_courseObjectif == 'culture' || _courseObjectif == 'revision') {
        advance();
      } else {
        _showExplicationDialog(_currentLecon, () => advance());
      }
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
    final isDesktop = context.isDesktop;
    final isLargeDesktop = context.isLargeDesktop;
    final matiere = ModulesRegistry.getMatiere(widget.matiereId);
    final notion = ModulesRegistry.getNotions(
      widget.matiereId,
    ).where((n) => n.id == widget.notionId).firstOrNull;
    final exercices = ModulesRegistry.getExercicesByNotion(
      widget.matiereId,
      widget.notionId,
    );

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            backgroundColor: c.background,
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
                          if (notion != null) notion.titre,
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
                        _currentLecon.titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  )
                : Row(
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
                                        'totalConcepts':
                                            '${_currentSections.length}',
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
              // ── Bascule Flashcards / Fiche (mode Révision) ────────────────
              if (_courseObjectif == 'revision')
                IconButton(
                  icon: Icon(
                    _flashcardsMode
                        ? Icons.article_outlined
                        : Icons.style_rounded,
                  ),
                  tooltip: _flashcardsMode
                      ? context.t('flashcards.switch_to_sheet')
                      : context.t('flashcards.switch_to_cards'),
                  onPressed: () =>
                      setState(() => _flashcardsMode = !_flashcardsMode),
                ),
              // ── Lecture bonus / explication (mode Culture) ────────────────
              if (_courseObjectif == 'culture' &&
                  _currentLecon.explicationDetaillee != null &&
                  _currentLecon.explicationDetaillee!.trim().isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.auto_stories_rounded),
                  tooltip: context.t('lesson_ui.culture_bonus_tooltip'),
                  onPressed: () => _showDetailleeContent(
                    _currentLecon.explicationDetaillee!,
                    () {},
                  ),
                ),
              // ── Studio crayon (cours personnalisé uniquement) ─────────────
              if (context.read<CustomCoursesProvider>().isCustomMatiere(
                widget.matiereId,
              ))
                IconButton(
                  icon: const Icon(Icons.edit_note_rounded),
                  tooltip: context.t('lesson_ui.open_in_studio'),
                  onPressed: _openStudio,
                ),
              // ── Bulle tuteur IA (mobile ou desktop compact 1024-1279) ──────
              if (!isLargeDesktop)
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
              if (widget.matiereId == 'algo' && !isLargeDesktop)
                IconButton(
                  icon: const Icon(Icons.code),
                  tooltip: context.t('lesson_ui.open_terminal'),
                  onPressed: () => _openAlgoTerminal(context),
                ),
              if (isDesktop) const SizedBox(width: 8),
            ],
          ),
          body: _flashcardsMode
              ? RevisionFlashcardsView(
                  cards: [
                    for (var l = 0; l < lecons.length; l++)
                      for (final sec in (sectionsPerLesson[l].isNotEmpty
                          ? sectionsPerLesson[l]
                          : [
                              LessonSection(
                                title: lecons[l].titre,
                                blockType: LessonBlockType.definition,
                                bodyLines: lecons[l].contenu.split('\n'),
                              ),
                            ]))
                        RevisionFlashcardItem(
                          lessonTitle: lecons[l].titre,
                          section: sec,
                        ),
                  ],
                  exercicesCount: exercices.length,
                  onDeckCompleted: () {
                    context.read<ProgressionProvider>().markNotionCompleted(
                      widget.matiereId,
                      widget.notionId,
                    );
                  },
                  onStartExercises: exercices.isNotEmpty
                      ? () => context.push(
                          '/exercice/${widget.matiereId}/${widget.notionId}/0',
                        )
                      : null,
                )
              : isDesktop
              ? _buildDesktopReaderBody(
                  context: context,
                  combinedProgress: combinedProgress,
                  showRightPanel: isLargeDesktop,
                  exercicesCount: exercices.length,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Barre de progression interactive par étapes ──────────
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
                            borderRadius: BorderRadius.circular(
                              AppRadius.bubble,
                            ),
                            boxShadow: AppShadows.cardLight(),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Sélecteur de leçons (si plusieurs leçons)
                              if (lecons.length > 1) ...[
                                Row(
                                  children: [
                                    for (var l = 0; l < lecons.length; l++) ...[
                                      if (l > 0) const SizedBox(width: 8),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () => _goToLesson(l),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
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
                                                      alpha: isDark
                                                          ? 0.25
                                                          : 0.12,
                                                    )
                                                  : c.subtleSurface,
                                              borderRadius:
                                                  BorderRadius.circular(10),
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
                                                      Icons
                                                          .check_circle_rounded,
                                                      size: 14,
                                                      color: primary,
                                                    ),
                                                    const SizedBox(width: 4),
                                                  ],
                                                  Text(
                                                    context.t(
                                                      'lesson_ui.lesson_n',
                                                      {'n': '${l + 1}'},
                                                    ),
                                                    style: context
                                                        .text
                                                        .bodySmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              l == _lessonIndex
                                                              ? FontWeight.bold
                                                              : FontWeight.w500,
                                                          color:
                                                              l == _lessonIndex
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
                                          duration: const Duration(
                                            milliseconds: 250,
                                          ),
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
                                                      offset: const Offset(
                                                        0,
                                                        2,
                                                      ),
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
                                                    context.t(
                                                      'lesson_ui.concept_n',
                                                      {'n': '${i + 1}'},
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: context
                                                        .text
                                                        .labelSmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: c.onPrimary,
                                                        ),
                                                  ),
                                                ),
                                              ] else
                                                Text(
                                                  '${i + 1}',
                                                  style: context.text.labelSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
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
                            courseObjectif: _courseObjectif,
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
          bottomNavigationBar: (isDesktop || _flashcardsMode)
              ? null
              : SafeArea(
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

  Future<void> _openAlgoTerminal(BuildContext context) async {
    final ready = await promptExtensionDownload(
      context,
      'algo_interpreter',
      featureName: context.tRead('lesson_ui.terminal_feature_name'),
    );
    if (ready && context.mounted) {
      context.push('/terminal');
    }
  }

  Widget _buildDesktopReaderBody({
    required BuildContext context,
    required double combinedProgress,
    required bool showRightPanel,
    required int exercicesCount,
  }) {
    final c = context.colors;
    final primary = c.primary;
    final activeSection = _currentSections.isNotEmpty
        ? _currentSections[_sectionIndex.clamp(0, _currentSections.length - 1)]
        : null;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (!_showTutorial) _handleNext();
        },
        const SingleActivator(LogicalKeyboardKey.pageDown): () {
          if (!_showTutorial) _handleNext();
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (!_showTutorial && (!_isFirstSection || !_isFirstLesson)) {
            _handlePrevious();
          }
        },
        const SingleActivator(LogicalKeyboardKey.pageUp): () {
          if (!_showTutorial && (!_isFirstSection || !_isFirstLesson)) {
            _handlePrevious();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Colonne gauche : Sommaire interactif ──────────────────────────
            Container(
              key: _progressBarKey,
              width: 288,
              decoration: BoxDecoration(
                color: c.cardSurface,
                border: Border(right: BorderSide(color: c.divider)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.t('lesson_ui.outline_title'),
                                style: context.text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: c.primaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${(combinedProgress * 100).toInt()}%',
                                style: context.text.labelSmall?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: combinedProgress.clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: c.subtleSurface,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.t('lesson_ui.concept_of', {
                            'current': '$_currentConceptOffset',
                            'total': '$_totalConcepts',
                          }),
                          style: context.text.bodySmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: c.divider),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                      children: [
                        for (var l = 0; l < lecons.length; l++) ...[
                          if (lecons.length > 1)
                            InkWell(
                              onTap: () => _goToLesson(l),
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      l < _lessonIndex
                                          ? Icons.check_circle_rounded
                                          : Icons.menu_book_rounded,
                                      size: 16,
                                      color: l <= _lessonIndex
                                          ? primary
                                          : c.textSecondary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        lecons[l].titre,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: l == _lessonIndex
                                                  ? primary
                                                  : c.textPrimary,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          for (
                            var s = 0;
                            s < sectionsPerLesson[l].length;
                            s++
                          ) ...[
                            _buildOutlineConceptTile(
                              context: context,
                              title: sectionsPerLesson[l][s].title,
                              isActive: l == _lessonIndex && s == _sectionIndex,
                              isCompleted:
                                  l < _lessonIndex ||
                                  (l == _lessonIndex && s < _sectionIndex),
                              indented: lecons.length > 1,
                              onTap: () {
                                if (l == _lessonIndex) {
                                  _goToSection(s, animate: false);
                                } else {
                                  _goToLesson(l, sectionIndex: s);
                                }
                              },
                            ),
                          ],
                          if (l < lecons.length - 1) const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                  Divider(height: 1, color: c.divider),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.keyboard_rounded,
                          size: 15,
                          color: c.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.t('lesson_ui.keyboard_nav_hint'),
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Colonne centrale : Carte de lecture + boutons icônes centrés ──
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 940),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Bouton Précédent (icône seule, centré verticalement)
                        _buildDesktopCircleNavButton(
                          context: context,
                          icon: Icons.chevron_left_rounded,
                          tooltip: context.t('lesson_ui.previous'),
                          enabled: !_isFirstSection || !_isFirstLesson,
                          filled: false,
                          onPressed: _handlePrevious,
                        ),
                        const SizedBox(width: 14),

                        // Carte de lecture + navigation molette + compteur discret
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                key: _contentKey,
                                child: Listener(
                                  onPointerSignal: _handleDesktopWheel,
                                  child: AppCard(
                                    padding: EdgeInsets.zero,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.card,
                                      ),
                                      child: activeSection == null
                                          ? Center(
                                              child: Text(
                                                context.t(
                                                  'lesson_ui.no_lesson_found',
                                                ),
                                                style: context.text.bodyMedium,
                                              ),
                                            )
                                          : AnimatedSwitcher(
                                              duration: AppDurations.normal,
                                              layoutBuilder:
                                                  (
                                                    Widget? currentChild,
                                                    List<Widget>
                                                    previousChildren,
                                                  ) {
                                                    return Stack(
                                                      alignment:
                                                          Alignment.topCenter,
                                                      fit: StackFit.expand,
                                                      children: [
                                                        ...previousChildren,
                                                        if (currentChild !=
                                                            null)
                                                          currentChild,
                                                      ],
                                                    );
                                                  },
                                              child: LessonSectionCard(
                                                key: ValueKey(
                                                  'desk_${_lessonIndex}_$_sectionIndex',
                                                ),
                                                section: activeSection,
                                                contexte: notionContexte,
                                                isActive: true,
                                                isDesktopLayout: true,
                                                scrollController:
                                                    _desktopCardScrollCtrl,
                                                courseObjectif: _courseObjectif,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.cardSurface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: Text(
                                    context.t('lesson_ui.concept_of', {
                                      'current': '${_sectionIndex + 1}',
                                      'total': '${_currentSections.length}',
                                    }),
                                    style: context.text.labelSmall?.copyWith(
                                      color: c.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Bouton Suivant / Terminer (icône seule, centré verticalement)
                        _buildDesktopCircleNavButton(
                          key: _nextBtnKey,
                          context: context,
                          icon: _isLastSection && _isLastLesson
                              ? Icons.check_rounded
                              : Icons.chevron_right_rounded,
                          tooltip: !_isLastSection
                              ? context.t('lesson_ui.next_concept')
                              : (_isLastLesson
                                    ? context.t('lesson_ui.finish_lesson')
                                    : context.t('lesson_ui.next_lesson')),
                          enabled: true,
                          filled: true,
                          onPressed: _handleNext,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ── Panneau droit contextuel (>= 1280 px) ────────────────────────
            if (showRightPanel)
              SizedBox(
                width: 300,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 20, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppCard(
                        key: _aiTutorKey,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppBrandPalette.coursAccent
                                            .withValues(alpha: 0.25),
                                        blurRadius: 8,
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
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    context.t('lesson_ui.ai_panel_title'),
                                    style: context.text.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              context.t('lesson_ui.ai_panel_desc'),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            AppButton(
                              label: context.t('lesson_ui.ai_panel_cta'),
                              icon: Icons.psychology_rounded,
                              fullWidth: true,
                              onPressed: _openAiTutor,
                            ),
                          ],
                        ),
                      ),
                      if (_currentLecon.explicationDetaillee != null ||
                          exercicesCount > 0 ||
                          widget.matiereId == 'algo') ...[
                        const SizedBox(height: 14),
                        AppCard(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.t('lesson_ui.tools_panel_title'),
                                style: context.text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (_currentLecon.explicationDetaillee !=
                                  null) ...[
                                AppButton(
                                  label: context.t(
                                    'lesson_ui.detailed_explanation_btn',
                                  ),
                                  icon: Icons.lightbulb_outline_rounded,
                                  variant: AppButtonVariant.tonal,
                                  fullWidth: true,
                                  onPressed: () => _showDetailleeContent(
                                    _currentLecon.explicationDetaillee!,
                                    () {},
                                  ),
                                ),
                                if (exercicesCount > 0 ||
                                    widget.matiereId == 'algo')
                                  const SizedBox(height: 10),
                              ],
                              if (exercicesCount > 0) ...[
                                AppButton(
                                  label: context.t(
                                    'lesson_ui.exercises_available_count',
                                    {'count': '$exercicesCount'},
                                  ),
                                  icon: Icons.quiz_rounded,
                                  variant: AppButtonVariant.outlined,
                                  fullWidth: true,
                                  onPressed: () => context.push(
                                    '/exercice/${widget.matiereId}/${widget.notionId}/0',
                                  ),
                                ),
                                if (widget.matiereId == 'algo')
                                  const SizedBox(height: 10),
                              ],
                              if (widget.matiereId == 'algo')
                                AppButton(
                                  label: context.t(
                                    'lesson_ui.open_terminal_btn',
                                  ),
                                  icon: Icons.code_rounded,
                                  variant: AppButtonVariant.tonal,
                                  fullWidth: true,
                                  onPressed: () => _openAlgoTerminal(context),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopCircleNavButton({
    Key? key,
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required bool filled,
    required VoidCallback onPressed,
  }) {
    final c = context.colors;
    return Opacity(
      opacity: enabled ? 1.0 : 0.28,
      child: Tooltip(
        message: tooltip,
        child: Material(
          key: key,
          color: filled ? c.primary : c.cardSurface,
          shape: CircleBorder(
            side: filled ? BorderSide.none : BorderSide(color: c.border),
          ),
          elevation: filled && enabled ? 2 : 0,
          shadowColor: c.primary.withValues(alpha: 0.3),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? onPressed : null,
            hoverColor: filled
                ? c.onPrimary.withValues(alpha: 0.12)
                : c.primary.withValues(alpha: 0.08),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                icon,
                size: 28,
                color: filled ? c.onPrimary : c.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutlineConceptTile({
    required BuildContext context,
    required String title,
    required bool isActive,
    required bool isCompleted,
    required bool indented,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(left: indented ? 14 : 0, bottom: 3),
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: isActive ? c.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: AppDurations.fast,
                    curve: Curves.easeOutCubic,
                    width: 3,
                    height: isActive ? 18 : 0,
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  SizedBox(width: isActive ? 7 : 10),
                  Icon(
                    isCompleted
                        ? Icons.check_circle_rounded
                        : (isActive
                              ? Icons.radio_button_checked_rounded
                              : Icons.circle_outlined),
                    size: 16,
                    color: isCompleted
                        ? c.success
                        : (isActive ? c.primary : c.textDisabled),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: isActive
                            ? c.primary
                            : (isCompleted ? c.textPrimary : c.textSecondary),
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
