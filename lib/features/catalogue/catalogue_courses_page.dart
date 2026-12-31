import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/locale_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/catalog_subjects_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_text_field.dart';
import '../social/public_profile_page.dart';

class CatalogueCoursesPage extends StatefulWidget {
  const CatalogueCoursesPage({super.key});

  @override
  State<CatalogueCoursesPage> createState() => _CatalogueCoursesPageState();
}

class _CatalogueCoursesPageState extends State<CatalogueCoursesPage> {
  String _selectedLevel = 'all';
  String _selectedClasse = 'all';
  String _selectedLanguage = LocaleProvider.currentLanguageCode;
  CatalogSubject? _selectedSubject;
  String? _selectedTeacherId;

  final TextEditingController _searchController = TextEditingController();
  List<TeacherCourseItem> _allCourses = [];
  List<CatalogSubject> _subjects = [];
  bool _isLoading = true;
  String? _errorMessage;
  final Set<String> _downloadingCourseIds = {};

  List<_LevelFilter> _levels(BuildContext context) => [
    _LevelFilter('all', context.t('catalog_ui.level_all')),
    _LevelFilter('primaire', context.t('catalog_ui.level_primary')),
    _LevelFilter('secondaire', context.t('catalog_ui.level_secondary')),
    _LevelFilter('superieur', context.t('catalog_ui.level_higher')),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait([
        TeacherCoursesService.fetchCatalog(
          schoolLevel: _selectedLevel == 'all' ? null : _selectedLevel,
          searchQuery: null,
          forceRefresh: forceRefresh,
        ),
        CatalogSubjectsService.fetchSubjects(
          schoolLevel: _selectedLevel == 'all' ? null : _selectedLevel,
          classe: _selectedClasse == 'all' ? null : _selectedClasse,
          forceRefresh: forceRefresh,
        ),
      ]);
      if (!mounted) return;
      final courses = results[0] as List<TeacherCourseItem>;
      final subjects = results[1] as List<CatalogSubject>;
      setState(() {
        _allCourses = courses;
        _subjects = subjects;
        if (_selectedSubject != null &&
            !subjects.any((s) => s.id == _selectedSubject!.id)) {
          _selectedSubject = null;
          _selectedTeacherId = null;
        }
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _allCourses = [];
          _isLoading = false;
          _errorMessage = context.tRead('catalog_ui.network_error_body');
        });
      }
    }
  }

  Future<void> _refreshSubjectsOnly() async {
    final subjects = await CatalogSubjectsService.fetchSubjects(
      schoolLevel: _selectedLevel == 'all' ? null : _selectedLevel,
      classe: _selectedClasse == 'all' ? null : _selectedClasse,
    );
    if (!mounted) return;
    setState(() {
      _subjects = subjects;
      if (_selectedSubject != null &&
          !subjects.any((s) => s.id == _selectedSubject!.id)) {
        _selectedSubject = null;
        _selectedTeacherId = null;
      }
    });
  }

  List<String> get _availableClasses {
    if (_selectedLevel == 'all') return const [];
    return CatalogTaxonomy.classesByLevel[_selectedLevel] ?? const [];
  }

  bool _courseMatchesLanguage(TeacherCourseItem course) {
    if (_selectedLanguage == 'all') return true;
    return course.language == _selectedLanguage;
  }

  bool _courseMatchesClass(TeacherCourseItem course, String cls) {
    if (cls == 'all') return true;
    return (course.classe ?? '').trim().toLowerCase() ==
        cls.trim().toLowerCase();
  }

  bool _courseMatchesSubject(TeacherCourseItem course, CatalogSubject subj) {
    if (course.subjectId != null && course.subjectId!.isNotEmpty) {
      return course.subjectId == subj.id;
    }
    final subjName = subj.name.trim().toLowerCase();
    final matName = course.matiereNom.trim().toLowerCase();
    return matName == subjName ||
        matName.contains(subjName) ||
        subjName.contains(matName);
  }

  int _countCoursesForSubject(CatalogSubject subj) {
    return _allCourses.where((course) {
      if (!_courseMatchesLanguage(course)) return false;
      if (!_courseMatchesClass(course, _selectedClasse)) return false;
      return _courseMatchesSubject(course, subj);
    }).length;
  }

  List<TeacherCourseItem> get _filteredCourses {
    final q = _searchController.text.trim().toLowerCase();
    return _allCourses.where((course) {
      if (!_courseMatchesLanguage(course)) return false;
      if (!_courseMatchesClass(course, _selectedClasse)) return false;
      if (_selectedSubject != null &&
          !_courseMatchesSubject(course, _selectedSubject!)) {
        return false;
      }
      if (_selectedTeacherId != null &&
          course.teacherId != _selectedTeacherId) {
        return false;
      }
      if (q.isNotEmpty) {
        final inTitle = course.titre.toLowerCase().contains(q);
        final inMat = course.matiereNom.toLowerCase().contains(q);
        final inTeacher = course.teacherName.toLowerCase().contains(q);
        final inDesc = course.description.toLowerCase().contains(q);
        if (!inTitle && !inMat && !inTeacher && !inDesc) return false;
      }
      return true;
    }).toList();
  }

  List<(String, String)> get _teachersInCurrentSelection {
    final seen = <String, String>{};
    for (final c in _allCourses) {
      if (!_courseMatchesLanguage(c)) continue;
      if (!_courseMatchesClass(c, _selectedClasse)) continue;
      if (_selectedSubject != null &&
          !_courseMatchesSubject(c, _selectedSubject!)) {
        continue;
      }
      if (c.teacherId.isNotEmpty) {
        seen[c.teacherId] = c.teacherName;
      }
    }
    return seen.entries.map((e) => (e.key, e.value)).toList();
  }

  Future<void> _downloadCourse(TeacherCourseItem course) async {
    final c = context.colors;
    final customProvider = context.read<CustomCoursesProvider>();
    if (customProvider.modules.any((m) => m.matiere.id == course.matiereId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tRead('catalog_ui.already_installed'))),
      );
      return;
    }
    setState(() => _downloadingCourseIds.add(course.id));
    try {
      TeacherCoursesService.markAsPublic(course.matiereId);
      final package = course.toPackage();
      final err = await customProvider.importCourse(package);
      if (err != null) {
        throw Exception(err);
      }
      if (mounted) {
        await context.read<ProgressionProvider>().resetProgression(
          package.matiere.id,
        );
      }
      await TeacherCoursesService.incrementDownloads(course.id);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        final ctrl = messenger.showSnackBar(
          SnackBar(
            backgroundColor: c.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            dismissDirection: DismissDirection.horizontal,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            content: Text(
              context.tRead('catalog_ui.downloaded_success', {
                'title': course.titre,
              }),
            ),
            action: SnackBarAction(
              label: context.tRead('catalog_ui.open'),
              textColor: c.onPrimary,
              onPressed: () => context.push('/cours/${course.matiereId}'),
            ),
          ),
        );
        Future.delayed(const Duration(seconds: 4), ctrl.close);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: c.error,
            content: Text(
              context.tRead('catalog_ui.download_error', {'error': '$e'}),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingCourseIds.remove(course.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final provider = context.watch<CustomCoursesProvider>();
    final courses = _filteredCourses;
    final teachers = _teachersInCurrentSelection;
    final showSubjectsGrid =
        _selectedSubject == null &&
        _searchController.text.trim().isEmpty &&
        _subjects.isNotEmpty;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          _selectedSubject != null
              ? _selectedSubject!.name
              : context.t('catalog_ui.public_courses_title'),
          style: context.text.titleLarge,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_selectedSubject != null) {
              setState(() {
                _selectedSubject = null;
                _selectedTeacherId = null;
              });
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
        elevation: 0,
        backgroundColor: c.background,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: context.t('common.refresh'),
            onPressed: () => _loadData(forceRefresh: true),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ── Barre de recherche + Filtres Niveau / Classe ──────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppTextField(
                    controller: _searchController,
                    hintText: context.t('catalog_ui.search_hint'),
                    prefixIcon: Icons.search_rounded,
                    onSubmitted: (_) => setState(() {}),
                    onChanged: (_) => setState(() {}),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: c.textSecondary,
                              size: 18,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                  const SizedBox(height: 10),
                  // Langue des cours (par défaut celle de l'app)
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final lang in [
                          (
                            LocaleProvider.currentLanguageCode,
                            LocaleProvider.currentOption.nativeName,
                          ),
                          ('all', context.t('catalog_ui.lang_all')),
                          for (final opt in LocaleProvider.supportedLanguages)
                            if (opt.code != LocaleProvider.currentLanguageCode)
                              (opt.code, opt.nativeName),
                        ]) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: AppChip(
                              label: lang.$2,
                              selected: _selectedLanguage == lang.$1,
                              showCheck: false,
                              onTap: () => setState(() {
                                _selectedLanguage = lang.$1;
                                _selectedTeacherId = null;
                              }),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Niveau
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _levels(context).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final lvl = _levels(context)[i];
                        return AppChip(
                          label: lvl.label,
                          selected: _selectedLevel == lvl.key,
                          showCheck: false,
                          onTap: () {
                            setState(() {
                              _selectedLevel = lvl.key;
                              _selectedClasse = 'all';
                              _selectedSubject = null;
                              _selectedTeacherId = null;
                            });
                            _loadData();
                          },
                        );
                      },
                    ),
                  ),
                  // Classes (si niveau sélectionné)
                  if (_availableClasses.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _availableClasses.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, i) {
                          final cls = i == 0 ? 'all' : _availableClasses[i - 1];
                          final label = i == 0
                              ? context.t('catalog_ui.all_classes')
                              : CatalogTaxonomy.displayLabel(cls);
                          return AppChip(
                            label: label,
                            selected: _selectedClasse == cls,
                            showCheck: false,
                            onTap: () {
                              setState(() {
                                _selectedClasse = cls;
                                _selectedTeacherId = null;
                              });
                              _refreshSubjectsOnly();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                  // Filtre matière active / enseignants
                  if (_selectedSubject != null || teachers.length > 1) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          if (_selectedSubject != null) ...[
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InputChip(
                                label: Text(_selectedSubject!.name),
                                avatar: Icon(
                                  CustomCoursePackage.iconFromKey(
                                    _selectedSubject!.iconKey,
                                  ),
                                  size: 16,
                                  color: c.primary,
                                ),
                                onDeleted: () => setState(() {
                                  _selectedSubject = null;
                                  _selectedTeacherId = null;
                                }),
                              ),
                            ),
                          ],
                          if (_selectedSubject != null &&
                              teachers.length > 1) ...[
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: AppChip(
                                label: context.t('catalog_ui.all_teachers'),
                                selected: _selectedTeacherId == null,
                                showCheck: false,
                                onTap: () =>
                                    setState(() => _selectedTeacherId = null),
                              ),
                            ),
                            ...teachers.map(
                              (t) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: AppChip(
                                  label: t.$2,
                                  selected: _selectedTeacherId == t.$1,
                                  showCheck: false,
                                  onTap: () =>
                                      setState(() => _selectedTeacherId = t.$1),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // ── Contenu ───────────────────────────────────────────────────
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                  ? AppEmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: context.t('catalog_ui.connection_failed'),
                      subtitle: _errorMessage!,
                      actionLabel: context.t('common.retry'),
                      onAction: () => _loadData(forceRefresh: true),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _loadData(forceRefresh: true),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final cols = w > 1400
                              ? 4
                              : w > 1050
                              ? 3
                              : w > 650
                              ? 2
                              : 1;
                          final hPad = w > AppBreakpoints.largeDesktop
                              ? w * 0.08
                              : w > 800
                              ? w * 0.05
                              : 16.0;

                          return CustomScrollView(
                            slivers: [
                              // Grille des matières du catalogue
                              if (showSubjectsGrid) ...[
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      hPad,
                                      8,
                                      hPad,
                                      10,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.category_rounded,
                                          size: 18,
                                          color: c.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _selectedClasse != 'all'
                                              ? context.t(
                                                  'catalog_ui.subjects_for_class',
                                                  {
                                                    'classe':
                                                        CatalogTaxonomy.displayLabel(
                                                          _selectedClasse,
                                                        ),
                                                  },
                                                )
                                              : context.t(
                                                  'catalog_ui.subjects_heading',
                                                ),
                                          style: context.text.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                color: c.textPrimary,
                                              ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          '${_subjects.length}',
                                          style: context.text.labelSmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: hPad,
                                  ),
                                  sliver: SliverGrid(
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: w > 1100
                                              ? 4
                                              : w > 700
                                              ? 3
                                              : 2,
                                          mainAxisSpacing: 10,
                                          crossAxisSpacing: 10,
                                          mainAxisExtent: 86,
                                        ),
                                    delegate: SliverChildBuilderDelegate((
                                      context,
                                      i,
                                    ) {
                                      final subj = _subjects[i];
                                      final count = _countCoursesForSubject(
                                        subj,
                                      );
                                      final accent =
                                          CustomCoursePackage.colorFromHex(
                                            subj.colorHex,
                                          );
                                      final icon =
                                          CustomCoursePackage.iconFromKey(
                                            subj.iconKey,
                                          );
                                      return AppCard(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        onTap: () => setState(() {
                                          _selectedSubject = subj;
                                          _selectedTeacherId = null;
                                        }),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                              ),
                                              child: Icon(
                                                icon,
                                                color: accent,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    subj.name,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: context
                                                        .text
                                                        .labelLarge
                                                        ?.copyWith(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: c.textPrimary,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    context.t(
                                                      'catalog_ui.subject_course_count',
                                                      {'count': '$count'},
                                                    ),
                                                    style: context
                                                        .text
                                                        .bodySmall
                                                        ?.copyWith(
                                                          fontSize: 11,
                                                          color:
                                                              c.textSecondary,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }, childCount: _subjects.length),
                                  ),
                                ),
                              ],

                              // En-tête liste des cours
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    hPad,
                                    showSubjectsGrid ? 18 : 8,
                                    hPad,
                                    10,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.menu_book_rounded,
                                        size: 18,
                                        color: c.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _selectedSubject != null
                                            ? context.t(
                                                'catalog_ui.courses_in_subject',
                                                {
                                                  'count': '${courses.length}',
                                                },
                                              )
                                            : context.t(
                                                'catalog_ui.all_available_courses',
                                                {
                                                  'count': '${courses.length}',
                                                },
                                              ),
                                        style: context.text.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: c.textPrimary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              if (courses.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: AppEmptyState(
                                    icon: Icons.menu_book_rounded,
                                    title: context.t(
                                      'catalog_ui.no_courses_found',
                                    ),
                                    subtitle: _selectedLanguage != 'all' &&
                                            _allCourses.isNotEmpty
                                        ? context.t(
                                            'catalog_ui.no_courses_in_language',
                                          )
                                        : (_selectedSubject != null
                                              ? context.t(
                                                  'catalog_ui.no_courses_in_subject',
                                                )
                                              : context.t(
                                                  'catalog_ui.no_courses_sub',
                                                )),
                                    actionLabel: _selectedLanguage != 'all' &&
                                            _allCourses.isNotEmpty
                                        ? context.t(
                                            'catalog_ui.show_all_languages_btn',
                                          )
                                        : null,
                                    onAction: _selectedLanguage != 'all' &&
                                            _allCourses.isNotEmpty
                                        ? () => setState(
                                            () => _selectedLanguage = 'all',
                                          )
                                        : null,
                                  ),
                                )
                              else if (cols == 1)
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    hPad,
                                    0,
                                    hPad,
                                    24,
                                  ),
                                  sliver: SliverList.builder(
                                    itemCount: courses.length,
                                    itemBuilder: (context, i) {
                                      final course = courses[i];
                                      final isInstalled = provider.modules.any(
                                        (m) => m.matiere.id == course.matiereId,
                                      );
                                      final isDownloading =
                                          _downloadingCourseIds.contains(
                                            course.id,
                                          );
                                      return _CourseCard(
                                        course: course,
                                        isInstalled: isInstalled,
                                        isDownloading: isDownloading,
                                        isGrid: false,
                                        onDownload: () =>
                                            _downloadCourse(course),
                                        onOpen: () => context.push(
                                          '/cours/${course.matiereId}',
                                        ),
                                      );
                                    },
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    hPad,
                                    0,
                                    hPad,
                                    24,
                                  ),
                                  sliver: SliverGrid(
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: cols,
                                          mainAxisSpacing: 14,
                                          crossAxisSpacing: 14,
                                          childAspectRatio:
                                              (((w -
                                                              2 * hPad -
                                                              (cols - 1) *
                                                                  14.0) /
                                                          cols) /
                                                      365.0)
                                                  .clamp(0.60, 2.0),
                                        ),
                                    delegate: SliverChildBuilderDelegate((
                                      context,
                                      i,
                                    ) {
                                      final course = courses[i];
                                      final isInstalled = provider.modules.any(
                                        (m) => m.matiere.id == course.matiereId,
                                      );
                                      final isDownloading =
                                          _downloadingCourseIds.contains(
                                            course.id,
                                          );
                                      return _CourseCard(
                                        course: course,
                                        isInstalled: isInstalled,
                                        isDownloading: isDownloading,
                                        isGrid: true,
                                        onDownload: () =>
                                            _downloadCourse(course),
                                        onOpen: () => context.push(
                                          '/cours/${course.matiereId}',
                                        ),
                                      );
                                    }, childCount: courses.length),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Card cours ────────────────────────────────────────────────────────────────

class _CourseCard extends StatelessWidget {
  final TeacherCourseItem course;
  final bool isInstalled, isDownloading, isGrid;
  final VoidCallback onDownload, onOpen;

  const _CourseCard({
    required this.course,
    required this.isInstalled,
    required this.isDownloading,
    required this.isGrid,
    required this.onDownload,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final couleur = CustomCoursePackage.colorFromHex(course.couleur);
    final icone = CustomCoursePackage.iconFromKey(course.icone);

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          course.titre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PublicProfilePage(
                  userId: course.teacherId,
                  initialName: course.teacherName,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 8,
                  backgroundColor: c.primary.withValues(alpha: 0.2),
                  child: Icon(Icons.person, size: 10, color: c.primary),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    context.t('catalog_ui.by_teacher', {
                      'name': course.teacherName,
                    }),
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                Icon(Icons.verified_rounded, size: 12, color: c.info),
              ],
            ),
          ),
        ),
        const SizedBox(height: 5),
        if (course.description.isNotEmpty) ...[
          Text(
            course.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.35,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
        ],
        if (isGrid) const Spacer() else const SizedBox(height: 8),
        Row(
          children: [
            _Pill(
              icon: Icons.schedule_rounded,
              label: '${course.durationMinutes} min',
            ),
            const SizedBox(width: 7),
            _Pill(
              icon: Icons.download_done_rounded,
              label: '${course.downloadsCount}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (isInstalled)
          AppButton(
            label: context.t('catalog_ui.installed_open'),
            icon: Icons.check_circle_rounded,
            variant: AppButtonVariant.outlined,
            color: c.success,
            fullWidth: true,
            onPressed: onOpen,
          )
        else
          AppButton(
            label: isDownloading
                ? context.t('catalog_ui.downloading')
                : context.t('catalog_ui.download'),
            icon: Icons.download_rounded,
            loading: isDownloading,
            fullWidth: true,
            onPressed: isDownloading ? null : onDownload,
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: isGrid ? 0 : 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: isInstalled ? onOpen : (isDownloading ? null : onDownload),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 120,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Cover(course: course, couleur: couleur, icone: icone),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppBrandPalette.shadow.withValues(alpha: 0.25),
                              AppBrandPalette.shadow.withValues(alpha: 0),
                              AppBrandPalette.shadow.withValues(alpha: 0.6),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Row(
                        children: [
                          _Tag(
                            label: course.language.toUpperCase(),
                            color: c.primary,
                          ),
                          const SizedBox(width: 5),
                          _Tag(
                            label: _localizedLevel(
                              context,
                              course.schoolLevel,
                            ).toUpperCase(),
                            color: c.warning,
                          ),
                          if (course.classe != null &&
                              course.classe!.trim().isNotEmpty) ...[
                            const SizedBox(width: 5),
                            _Tag(
                              label: CatalogTaxonomy.displayLabel(
                                course.classe!.trim(),
                              ),
                              color: c.info,
                            ),
                          ],
                        ],
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: c.success,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.public,
                              size: 10,
                              color: AppBrandPalette.onGradient,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              context.t('catalog_ui.public_badge'),
                              style: context.text.labelSmall?.copyWith(
                                fontSize: 9.5,
                                color: AppBrandPalette.onGradient,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 8,
                      left: 10,
                      right: 10,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: AppBrandPalette.onGradient.withValues(
                                alpha: 0.2,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              icone,
                              size: 13,
                              color: AppBrandPalette.onGradient,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              course.matiereNom.isNotEmpty
                                  ? course.matiereNom
                                  : course.titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: AppBrandPalette.onGradient,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                    color: AppBrandPalette.shadow.withValues(
                                      alpha: 0.54,
                                    ),
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (isGrid)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: body,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: body,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  final TeacherCourseItem course;
  final Color couleur;
  final IconData icone;

  const _Cover({
    required this.course,
    required this.couleur,
    required this.icone,
  });

  @override
  Widget build(BuildContext context) {
    final url = course.coverImageUrl;
    if (url != null && url.isNotEmpty) {
      if (url.startsWith('data:image')) {
        try {
          final ci = url.indexOf(',');
          return Image.memory(
            base64Decode(ci != -1 ? url.substring(ci + 1) : url),
            fit: BoxFit.cover,
          );
        } catch (_) {}
      } else if (url.startsWith('http')) {
        return Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      } else if (url.startsWith('assets/')) {
        return Image.asset(url, fit: BoxFit.cover);
      } else {
        return Image.file(
          File(url),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      }
    }
    return _fallback();
  }

  Widget _fallback() => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          couleur,
          couleur.withValues(alpha: 0.6),
          AppBrandPalette.onLightSurface,
        ],
      ),
    ),
    child: Center(
      child: Icon(
        icone,
        size: 52,
        color: AppBrandPalette.onGradient.withValues(alpha: 0.22),
      ),
    ),
  );
}

String _localizedLevel(BuildContext context, String level) {
  switch (level.toLowerCase()) {
    case 'primaire':
      return context.t('catalog_ui.level_primary');
    case 'secondaire':
      return context.t('catalog_ui.level_secondary');
    case 'superieur':
      return context.t('catalog_ui.level_higher');
    default:
      return level;
  }
}

class _LevelFilter {
  final String key, label;
  const _LevelFilter(this.key, this.label);
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(7),
      boxShadow: [
        BoxShadow(
          color: AppBrandPalette.shadow.withValues(alpha: 0.18),
          blurRadius: 3,
        ),
      ],
    ),
    child: Text(
      label,
      style: context.text.labelSmall?.copyWith(
        color: AppBrandPalette.onGradient,
        fontSize: 9.5,
        letterSpacing: 0.2,
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: c.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.text.bodySmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
