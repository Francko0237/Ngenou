import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/course_folder.dart';
import '../../../core/models/matiere.dart';
import '../../../core/models/projet.dart';
import '../../../core/providers/custom_courses_provider.dart';
import '../../../core/providers/defis_provider.dart';
import '../../../core/providers/progression_provider.dart';
import '../../../core/providers/projets_provider.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_chip.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_popup_menu.dart';
import '../../../modules/modules_registry.dart';
import '../../course_builder/manage_custom_course_page.dart';
import '../../projets/create_project_wizard_page.dart';
import '../../projets/projet_detail_page.dart';
import '../../projets/widgets/projet_card.dart';
import '../../projets/widgets/projet_context_menu.dart';
import '../widgets/matiere_card.dart';

class CoursTab extends StatefulWidget {
  final String username;
  final String userRole;
  final int selectedSubTab; // 0 = Mes cours, 1 = Projets
  final ValueChanged<int> onSubTabChanged;
  final VoidCallback onRefresh;
  final GlobalKey? toggleKey;
  final GlobalKey? folderSearchKey;

  const CoursTab({
    super.key,
    required this.username,
    required this.userRole,
    required this.selectedSubTab,
    required this.onSubTabChanged,
    required this.onRefresh,
    this.toggleKey,
    this.folderSearchKey,
  });

  @override
  State<CoursTab> createState() => _CoursTabState();
}

class _CoursTabState extends State<CoursTab> {
  static const bool _showProjetsInUi = false;
  late final PageController _pageController;

  bool _searchExpanded = false;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String? _activeFolderId;
  String? _draggingCourseId;
  String? _hoveredDropTargetId;
  final Map<String, GlobalKey> _folderDropKeys = {};
  final GlobalKey _newFolderDropKey = GlobalKey();
  final GlobalKey _removeFromFolderDropKey = GlobalKey();

  static const double _kDragFeedbackWidth = 176.0;
  static const double _kDragFeedbackHeight = 52.0;

  GlobalKey _keyForFolderDrop(String folderId) =>
      _folderDropKeys.putIfAbsent(folderId, GlobalKey.new);

  Rect? _rectForKey(GlobalKey key) {
    final obj = key.currentContext?.findRenderObject();
    if (obj is! RenderBox || !obj.hasSize || !obj.attached) return null;
    return obj.localToGlobal(Offset.zero) & obj.size;
  }

  void _updateHoveredDropTarget(
    Offset globalPointerPos,
    List<CourseFolder> visibleFolders,
    bool showNewFolder,
    bool showRemoveFromFolder,
  ) {
    final dragRect = Rect.fromCenter(
      center: globalPointerPos,
      width: _kDragFeedbackWidth,
      height: _kDragFeedbackHeight,
    );

    String? bestId;
    double bestArea = 0;

    void evaluate(String id, GlobalKey key) {
      final targetRect = _rectForKey(key);
      if (targetRect == null || !dragRect.overlaps(targetRect)) return;
      final inter = dragRect.intersect(targetRect);
      final area = inter.width * inter.height;
      if (area > bestArea) {
        bestArea = area;
        bestId = id;
      }
    }

    for (final folder in visibleFolders) {
      evaluate('folder:${folder.id}', _keyForFolderDrop(folder.id));
    }
    if (showNewFolder) {
      evaluate('new_folder', _newFolderDropKey);
    }
    if (showRemoveFromFolder) {
      evaluate('remove_folder', _removeFromFolderDropKey);
    }

    if (bestId != _hoveredDropTargetId) {
      if (bestId != null) {
        HapticFeedback.selectionClick();
      }
      if (mounted) {
        setState(() => _hoveredDropTargetId = bestId);
      }
    }
  }

  void _commitDropIfHovered(
    String courseId,
    List<CourseFolder> visibleFolders,
  ) {
    final target = _hoveredDropTargetId;
    if (mounted) {
      setState(() {
        _draggingCourseId = null;
        _hoveredDropTargetId = null;
      });
    }
    if (target == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (target == 'new_folder') {
        _showFolderFormDialog(initialCourseIdToMove: courseId);
        return;
      }
      if (target == 'remove_folder') {
        await context.read<CustomCoursesProvider>().moveCourseToFolder(
          courseId,
          null,
        );
        if (mounted) {
          _showSnack(context.tRead('courses.course_removed_from_folder'));
        }
        return;
      }
      if (target.startsWith('folder:')) {
        final folderId = target.substring(7);
        final folder = visibleFolders
            .where((f) => f.id == folderId)
            .firstOrNull;
        await context.read<CustomCoursesProvider>().moveCourseToFolder(
          courseId,
          folderId,
        );
        if (mounted && folder != null) {
          _showSnack(
            context.tRead('courses.course_moved_to', {'folder': folder.name}),
          );
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.selectedSubTab);
  }

  @override
  void didUpdateWidget(CoursTab old) {
    super.didUpdateWidget(old);
    if (old.selectedSubTab != widget.selectedSubTab) {
      _pageController.animateToPage(
        widget.selectedSubTab,
        duration: AppDurations.slow,
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() => _searchExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _searchCtrl.clear();
    _searchFocus.unfocus();
    setState(() {
      _searchQuery = '';
      _searchExpanded = false;
    });
  }

  List<Color> _folderPalette(AppColorTokens c) => [
    c.primary,
    c.info,
    c.success,
    c.warning,
    AppBrandPalette.aiAccent,
    c.error,
  ];

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _showFolderFormDialog({
    CourseFolder? existing,
    String? initialCourseIdToMove,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final palette = _folderPalette(context.colors);
    int selectedColor =
        existing?.colorValue ?? palette.first.toARGB32();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isValid = nameCtrl.text.trim().isNotEmpty;
            return AlertDialog(
              backgroundColor: c.cardSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sheet),
                side: BorderSide(color: c.border),
              ),
              title: Text(
                existing == null
                    ? ctx.tRead('courses.new_folder_title')
                    : ctx.tRead('courses.rename_folder_title'),
                style: ctx.text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      maxLength: 36,
                      onChanged: (_) => setDialogState(() {}),
                      onSubmitted: (_) {
                        if (nameCtrl.text.trim().isNotEmpty) {
                          Navigator.pop(ctx, true);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: ctx.tRead('courses.folder_name_hint'),
                        prefixIcon: Icon(
                          Icons.folder_rounded,
                          color: Color(selectedColor),
                        ),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      ctx.tRead('courses.folder_color_label'),
                      style: ctx.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: palette.map((swatch) {
                        final val = swatch.toARGB32();
                        final active = selectedColor == val;
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedColor = val),
                          child: AnimatedContainer(
                            duration: AppDurations.fast,
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: active ? c.textPrimary : Colors.transparent,
                                width: 2.2,
                              ),
                              boxShadow: active
                                  ? [
                                      BoxShadow(
                                        color: swatch.withValues(alpha: 0.35),
                                        blurRadius: 8,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: active
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ctx.tRead('common.cancel')),
                ),
                FilledButton(
                  onPressed: isValid ? () => Navigator.pop(ctx, true) : null,
                  child: Text(
                    existing == null
                        ? ctx.tRead('common.create')
                        : ctx.tRead('common.save'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true && mounted) {
      final provider = context.read<CustomCoursesProvider>();
      final name = nameCtrl.text.trim();
      if (existing == null) {
        final created = await provider.createFolder(
          name: name,
          colorValue: selectedColor,
        );
        if (initialCourseIdToMove != null && mounted) {
          await provider.moveCourseToFolder(initialCourseIdToMove, created.id);
          if (mounted) {
            _showSnack(
              context.tRead('courses.course_moved_to', {
                'folder': created.name,
              }),
            );
          }
        }
      } else {
        await provider.renameFolder(
          existing.id,
          name: name,
          colorValue: selectedColor,
        );
      }
    }
    nameCtrl.dispose();
  }

  Future<void> _confirmDeleteFolder(CourseFolder folder) async {
    final hasCourses = folder.courseIds.isNotEmpty;
    // 'cancel' | 'keep' | 'delete_all'
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return AlertDialog(
          backgroundColor: c.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            side: BorderSide(color: c.border),
          ),
          title: Text(ctx.tRead('courses.folder_delete_title')),
          content: Text(
            hasCourses
                ? ctx.tRead('courses.folder_delete_choice_body', {
                    'name': folder.name,
                    'count': '${folder.courseIds.length}',
                  })
                : ctx.tRead('courses.folder_delete_body', {
                    'name': folder.name,
                  }),
            style: ctx.text.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          actions: hasCourses
              ? [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'cancel'),
                    child: Text(ctx.tRead('common.cancel')),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, 'keep'),
                    child: Text(
                      ctx.tRead('courses.folder_delete_keep_courses'),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.error,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(ctx, 'delete_all'),
                    child: Text(
                      ctx.tRead('courses.folder_delete_with_courses'),
                    ),
                  ),
                ]
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'cancel'),
                    child: Text(ctx.tRead('common.cancel')),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.error,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(ctx, 'keep'),
                    child: Text(ctx.tRead('common.delete')),
                  ),
                ],
        );
      },
    );

    if ((choice == 'keep' || choice == 'delete_all') && mounted) {
      if (_activeFolderId == folder.id) {
        setState(() => _activeFolderId = null);
      }
      await context.read<CustomCoursesProvider>().deleteFolder(
        folder.id,
        deleteCourses: choice == 'delete_all',
      );
    }
  }

  Future<void> _showMoveToFolderSheet(String courseId) async {
    final provider = context.read<CustomCoursesProvider>();
    final currentFolderId = provider.folderIdForCourse(courseId);
    final folders = provider.folders;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return AppBottomSheet(
          title: ctx.tRead('courses.move_to_folder'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      ctx.tRead('courses.no_folders_yet'),
                      textAlign: TextAlign.center,
                      style: ctx.text.bodyMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  )
                else
                  ...folders.map((folder) {
                    final color = Color(folder.colorValue);
                    final isCurrent = currentFolderId == folder.id;
                    return ListTile(
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Icon(Icons.folder_rounded, color: color),
                      ),
                      title: Text(folder.name, style: ctx.text.titleSmall),
                      trailing: isCurrent
                          ? Icon(Icons.check_circle_rounded, color: c.primary)
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await provider.moveCourseToFolder(courseId, folder.id);
                        if (mounted) {
                          _showSnack(
                            context.tRead('courses.course_moved_to', {
                              'folder': folder.name,
                            }),
                          );
                        }
                      },
                    );
                  }),
                if (currentFolderId != null) ...[
                  const Divider(height: 16),
                  ListTile(
                    leading: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                      ),
                      child: Icon(
                        Icons.drive_file_move_rtl_outlined,
                        color: c.textSecondary,
                      ),
                    ),
                    title: Text(
                      ctx.tRead('courses.remove_from_folder'),
                      style: ctx.text.titleSmall,
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await provider.moveCourseToFolder(courseId, null);
                      if (mounted) {
                        _showSnack(
                          context.tRead('courses.course_removed_from_folder'),
                        );
                      }
                    },
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showFolderFormDialog(initialCourseIdToMove: courseId);
                  },
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: Text(ctx.tRead('courses.create_and_move')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteCourse(Matiere matiere) async {
    final isBuiltin = ModulesRegistry.isBuiltinMatiere(matiere.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return AlertDialog(
          backgroundColor: c.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            side: BorderSide(color: c.border),
          ),
          title: Text(
            ctx.tRead('courses.delete_course_title', {'name': matiere.nom}),
          ),
          content: Text(
            isBuiltin
                ? ctx.tRead('courses.delete_builtin_body')
                : ctx.tRead('courses.delete_custom_body'),
            style: ctx.text.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tRead('common.cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tRead('common.delete')),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      final provider = context.read<CustomCoursesProvider>();
      if (isBuiltin) {
        await provider.hideBuiltinCourse(matiere.id);
      } else {
        await provider.deleteCourse(matiere.id);
      }
      if (mounted) {
        _showSnack(context.tRead('courses.course_deleted_snack'));
      }
    }
  }

  Widget _iconActionButton({
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.primaryContainer : c.cardSurface,
        shape: CircleBorder(
          side: BorderSide(color: active ? c.primary : c.border),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              icon,
              size: 19,
              color: active ? c.primary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpandableSearchBar(BuildContext context) {
    final c = context.colors;
    return AnimatedSize(
      duration: AppDurations.normal,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _searchExpanded
          ? Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _searchQuery = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: context.t('courses.search_hint'),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: c.primary,
                  ),
                  suffixIcon: IconButton(
                    tooltip: context.t('common.close'),
                    onPressed: _closeSearch,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                  ),
                  filled: true,
                  fillColor: c.cardSurface,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.primary, width: 1.5),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final primary = c.primary;
    final progProvider = context.watch<ProgressionProvider>();
    final projetsProvider = context.watch<ProjetsProvider>();
    final customProvider = context.watch<CustomCoursesProvider>();
    final defisProvider = context.watch<DefisProvider>();

    final folders = customProvider.folders;
    final activeFolder = _activeFolderId == null
        ? null
        : folders.where((f) => f.id == _activeFolderId).firstOrNull;
    if (_activeFolderId != null && activeFolder == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _activeFolderId != null) {
          setState(() => _activeFolderId = null);
        }
      });
    }

    // Calcul des cours affichés (natives visibles + custom hors projets)
    final allCustomIds = customProvider.modules
        .map((m) => m.matiere.id)
        .toList();
    final inProjectIds = projetsProvider.projets
        .expand((p) => p.matiereIds)
        .toSet();
    final horsProjetIds = allCustomIds
        .where((id) => !inProjectIds.contains(id))
        .toSet();

    final matieres = ModulesRegistry.matieres.where((m) {
      if (!m.id.startsWith('custom_')) return true;
      return horsProjetIds.contains(m.id);
    }).toList();

    // Calcul des mini-stats
    double totalProg = 0;
    int evaluatedCount = 0;
    for (final m in matieres) {
      final p = progProvider.getProgressionGlobale(m.id);
      if (p > 0) {
        totalProg += p;
        evaluatedCount++;
      }
    }
    final avgProg = matieres.isNotEmpty && evaluatedCount > 0
        ? (totalProg / matieres.length).clamp(0.0, 100.0)
        : 0.0;
    final streak = defisProvider.history.length;
    final hasHiddenBuiltins = customProvider.hiddenBuiltinIds.isNotEmpty;

    if (context.isDesktop) {
      return _buildDesktopLayout(
        context: context,
        matieres: matieres,
        folders: folders,
        activeFolder: activeFolder,
        hasHiddenBuiltins: hasHiddenBuiltins,
        progProvider: progProvider,
        projetsProvider: projetsProvider,
        avgProg: avgProg,
        streak: streak,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final hPad = w > AppBreakpoints.largeDesktop
            ? w * 0.08
            : w > AppBreakpoints.feedMaxWidth
            ? w * 0.05
            : 18.0;
        final cols = w > 1100
            ? 4
            : w > 700
            ? 3
            : 2;
        final ratio = w > 900 ? 1.15 : 0.95;

        return Column(
          children: [
            // ─── Partie fixe : salutation + recherche + stats ──────────────
            SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('courses.greeting', {
                                  'name': widget.username,
                                }),
                                style: context.text.headlineMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.t('courses.ready_sub'),
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          key: widget.folderSearchKey,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _iconActionButton(
                              context: context,
                              icon: _searchExpanded
                                  ? Icons.search_off_rounded
                                  : Icons.search_rounded,
                              tooltip: context.t('courses.search_tooltip'),
                              active:
                                  _searchExpanded || _searchQuery.isNotEmpty,
                              onPressed:
                                  _searchExpanded ? _closeSearch : _openSearch,
                            ),
                            const SizedBox(width: 8),
                            _iconActionButton(
                              context: context,
                              icon: Icons.create_new_folder_outlined,
                              tooltip: context.t('courses.new_folder_tooltip'),
                              onPressed: () => _showFolderFormDialog(),
                            ),
                          ],
                        ),
                      ],
                    ),
                    _buildExpandableSearchBar(context),
                    if (widget.userRole == 'teacher' ||
                        widget.userRole == 'admin') ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          GestureDetector(
                            onTap: () => context
                                .push('/enseignant')
                                .then((_) => widget.onRefresh()),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.chip,
                                ),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.co_present_rounded,
                                    size: 16,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.t('courses.teacher_space'),
                                    style: context.text.labelSmall?.copyWith(
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (widget.userRole == 'admin')
                            GestureDetector(
                              onTap: () => context
                                  .push('/admin')
                                  .then((_) => widget.onRefresh()),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF7C3AED).withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.chip,
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF7C3AED).withValues(
                                      alpha: 0.38,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.admin_panel_settings_rounded,
                                      size: 16,
                                      color: Color(0xFF7C3AED),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      context.t('admin.hub_shortcut'),
                                      style: context.text.labelSmall?.copyWith(
                                        color: const Color(0xFF7C3AED),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Mini-Stats Bar
                    Row(
                      children: [
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.menu_book_rounded,
                            iconColor: c.info,
                            value: '${matieres.length}',
                            label: context.t('courses.subjects'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.check_circle_rounded,
                            iconColor: c.success,
                            value: '${avgProg.toStringAsFixed(0)}%',
                            label: context.t('courses.mastered'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.local_fire_department_rounded,
                            iconColor: c.warning,
                            value: streak > 0
                                ? context.t('courses.streak_days', {
                                    'count': '$streak',
                                  })
                                : context.t('courses.streak_active'),
                            label: context.t('courses.streak'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Accès allégé : Catalogue + Menu Outils & Bilan
                    Row(
                      key: _showProjetsInUi ? null : widget.toggleKey,
                      children: [
                        Expanded(
                          child: _quickToolChip(
                            context: context,
                            icon: Icons.public_rounded,
                            label: context.t('courses.public_catalog'),
                            color: c.info,
                            onTap: () => context.push('/catalogue'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _quickToolChip(
                            context: context,
                            icon: Icons.apps_rounded,
                            label: context.t('courses.tools_and_report'),
                            color: primary,
                            onTap: () =>
                                _openToolsSheet(context, hasHiddenBuiltins),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_showProjetsInUi) ...[
                      Center(
                        child: Container(
                          key: widget.toggleKey,
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 440),
                          decoration: BoxDecoration(
                            color: c.subtleSurface,
                            borderRadius: BorderRadius.circular(
                              AppRadius.bubble,
                            ),
                          ),
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          child: LayoutBuilder(
                            builder: (context, boxConstraints) {
                              final indicatorWidth =
                                  boxConstraints.maxWidth / 2;
                              return Stack(
                                children: [
                                  AnimatedPositioned(
                                    duration: AppDurations.slow,
                                    curve: Curves.easeOutCubic,
                                    left: widget.selectedSubTab == 0
                                        ? 0
                                        : indicatorWidth,
                                    top: 0,
                                    bottom: 0,
                                    width: indicatorWidth,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: c.elevatedSurface,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.chip,
                                        ),
                                        boxShadow: AppShadows.cardLight(),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _SubTabButton(
                                          label: context.t(
                                            'courses.my_courses_tab',
                                          ),
                                          icon: Icons.auto_stories_rounded,
                                          selected: widget.selectedSubTab == 0,
                                          onTap: () =>
                                              widget.onSubTabChanged(0),
                                        ),
                                      ),
                                      Expanded(
                                        child: _SubTabButton(
                                          label: context.t(
                                            'courses.projects_tab',
                                          ),
                                          icon: Icons.folder_special_rounded,
                                          selected: widget.selectedSubTab == 1,
                                          onTap: () =>
                                              widget.onSubTabChanged(1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ],
                ),
              ),
            ),

            // ─── Contenu principal ──────────────────────────────────────────
            Expanded(
              child: _showProjetsInUi
                  ? PageView(
                      controller: _pageController,
                      physics: const ClampingScrollPhysics(),
                      onPageChanged: widget.onSubTabChanged,
                      children: [
                        _buildCoursGridPage(
                          matieres: matieres,
                          folders: folders,
                          activeFolder: activeFolder,
                          progProvider: progProvider,
                          hPad: hPad,
                          cols: cols,
                          ratio: ratio,
                          isDesktop: false,
                        ),
                        _ProjetsPage(
                          projetsProvider: projetsProvider,
                          progProvider: progProvider,
                          hPad: hPad,
                          onRefresh: widget.onRefresh,
                        ),
                      ],
                    )
                  : _buildCoursGridPage(
                      matieres: matieres,
                      folders: folders,
                      activeFolder: activeFolder,
                      progProvider: progProvider,
                      hPad: hPad,
                      cols: cols,
                      ratio: ratio,
                      isDesktop: false,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopLayout({
    required BuildContext context,
    required List<Matiere> matieres,
    required List<CourseFolder> folders,
    required CourseFolder? activeFolder,
    required bool hasHiddenBuiltins,
    required ProgressionProvider progProvider,
    required ProjetsProvider projetsProvider,
    required double avgProg,
    required int streak,
  }) {
    final c = context.colors;
    final primary = c.primary;
    final showSidePanel = context.isLargeDesktop;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Colonne principale centrée ───────────────────────────────────────
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('courses.greeting', {
                                  'name': widget.username,
                                }),
                                style: context.text.headlineMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.t('courses.ready_sub'),
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Row(
                          key: widget.folderSearchKey,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _iconActionButton(
                              context: context,
                              icon: _searchExpanded
                                  ? Icons.search_off_rounded
                                  : Icons.search_rounded,
                              tooltip: context.t('courses.search_tooltip'),
                              active:
                                  _searchExpanded || _searchQuery.isNotEmpty,
                              onPressed:
                                  _searchExpanded ? _closeSearch : _openSearch,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _iconActionButton(
                              context: context,
                              icon: Icons.create_new_folder_outlined,
                              tooltip: context.t('courses.new_folder_tooltip'),
                              onPressed: () => _showFolderFormDialog(),
                            ),
                          ],
                        ),
                        if (!showSidePanel) ...[
                          const SizedBox(width: AppSpacing.sm),
                          _quickToolChip(
                            context: context,
                            icon: Icons.public_rounded,
                            label: context.t('courses.catalog_short'),
                            color: c.info,
                            onTap: () => context.push('/catalogue'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _quickToolChip(
                            context: context,
                            icon: Icons.apps_rounded,
                            label: context.t('courses.tools_short'),
                            color: primary,
                            onTap: () =>
                                _openToolsSheet(context, hasHiddenBuiltins),
                          ),
                        ],
                        if (widget.userRole == 'teacher' ||
                            widget.userRole == 'admin') ...[
                          const SizedBox(width: AppSpacing.sm),
                          _quickToolChip(
                            context: context,
                            icon: Icons.co_present_rounded,
                            label: context.t('courses.teacher_space'),
                            color: primary,
                            onTap: () => context
                                .push('/enseignant')
                                .then((_) => widget.onRefresh()),
                          ),
                        ],
                        if (widget.userRole == 'admin') ...[
                          const SizedBox(width: AppSpacing.sm),
                          _quickToolChip(
                            context: context,
                            icon: Icons.admin_panel_settings_rounded,
                            label: context.t('admin.hub_shortcut'),
                            color: const Color(0xFF7C3AED),
                            onTap: () => context
                                .push('/admin')
                                .then((_) => widget.onRefresh()),
                          ),
                        ],
                      ],
                    ),
                    _buildExpandableSearchBar(context),
                    if (!showSidePanel) ...[
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.menu_book_rounded,
                              iconColor: c.info,
                              value: '${matieres.length}',
                              label: context.t('courses.subjects'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.check_circle_rounded,
                              iconColor: c.success,
                              value: '${avgProg.toStringAsFixed(0)}%',
                              label: context.t('courses.mastered'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.local_fire_department_rounded,
                              iconColor: c.warning,
                              value: streak > 0
                                  ? context.t('courses.streak_days', {
                                      'count': '$streak',
                                    })
                                  : context.t('courses.streak_active'),
                              label: context.t('courses.active_streak'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Expanded(
                      child: _buildCoursGridPage(
                        matieres: matieres,
                        folders: folders,
                        activeFolder: activeFolder,
                        progProvider: progProvider,
                        hPad: 0,
                        cols: 3,
                        ratio: 1.02,
                        isDesktop: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit (Desktop large >= 1280 px) ─────────────────
        if (showSidePanel) ...[
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                0,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('courses.overview'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm + 4),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.menu_book_rounded,
                          color: c.info,
                          label: context.t('courses.subjects_followed'),
                          value: '${matieres.length}',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.check_circle_rounded,
                          color: c.success,
                          label: context.t('courses.avg_progress'),
                          value: '${avgProg.toStringAsFixed(0)}%',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.local_fire_department_rounded,
                          color: c.warning,
                          label: context.t('courses.active_streak'),
                          value: streak > 0
                              ? context.t('courses.streak_days', {
                                  'count': '$streak',
                                })
                              : context.t('courses.streak_active'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    key: _showProjetsInUi ? null : widget.toggleKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('courses.resources_tools'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.public_rounded,
                          color: c.info,
                          title: context.t('courses.public_catalog'),
                          subtitle: context.t('courses.public_catalog_sub'),
                          onTap: () => context.push('/catalogue'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.auto_awesome_rounded,
                          color: c.warning,
                          title: context.t('courses.ai_builder'),
                          subtitle: context.t('courses.ai_builder_sub'),
                          onTap: () => context.push('/course-builder'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.extension_rounded,
                          color: AppBrandPalette.aiAccent,
                          title: context.t('courses.extensions'),
                          subtitle: context.t('courses.extensions_sub'),
                          onTap: () => context.push('/extensions'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.bar_chart_rounded,
                          color: primary,
                          title: context.t('courses.progress_report'),
                          subtitle: context.t('courses.progress_report_sub'),
                          onTap: () => context.push('/progression'),
                        ),
                        if (hasHiddenBuiltins)
                          _desktopToolTile(
                            context: context,
                            icon: Icons.restore_rounded,
                            color: c.success,
                            title: context.t('courses.restore_builtin_courses'),
                            subtitle: context.t('courses.restore_builtin_sub'),
                            onTap: () async {
                              final msg = context.tRead(
                                'courses.builtin_restored_snack',
                              );
                              await context
                                  .read<CustomCoursesProvider>()
                                  .restoreBuiltinCourses();
                              if (mounted) {
                                _showSnack(msg);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCoursGridPage({
    required List<Matiere> matieres,
    required List<CourseFolder> folders,
    required CourseFolder? activeFolder,
    required ProgressionProvider progProvider,
    required double hPad,
    required int cols,
    required double ratio,
    required bool isDesktop,
  }) {
    final c = context.colors;
    final query = _searchQuery.trim().toLowerCase();
    final isSearching = query.isNotEmpty;
    final recent = progProvider.getMostRecentInProgressNotion();

    final visibleById = {for (final m in matieres) m.id: m};

    List<Matiere> coursesToShow;
    List<CourseFolder> foldersToShow = const [];

    if (isSearching) {
      coursesToShow = matieres
          .where((m) => m.nom.toLowerCase().contains(query))
          .toList();
    } else if (activeFolder != null) {
      coursesToShow = activeFolder.courseIds
          .map((id) => visibleById[id])
          .whereType<Matiere>()
          .toList();
    } else {
      foldersToShow = folders;
      final folderedIds = folders.expand((f) => f.courseIds).toSet();
      coursesToShow = matieres
          .where((m) => !folderedIds.contains(m.id))
          .toList();
    }

    final showNewFolderDrop =
        !isSearching && activeFolder == null && _draggingCourseId != null;
    final showRemoveFromFolderDrop =
        !isSearching && activeFolder != null && _draggingCourseId != null;

    final gridChildren = <Widget>[
      // 1. Dossiers existants (en vue racine)
      for (final folder in foldersToShow)
        _FolderGridCard(
          key: ValueKey('folder_${folder.id}'),
          dropKey: _keyForFolderDrop(folder.id),
          isDropHovered: _hoveredDropTargetId == 'folder:${folder.id}',
          folder: folder,
          courseCount: folder.courseIds
              .where((id) => visibleById.containsKey(id))
              .length,
          onTap: () => setState(() => _activeFolderId = folder.id),
          onRename: () => _showFolderFormDialog(existing: folder),
          onDelete: () => _confirmDeleteFolder(folder),
        ),

      // 2. Cartes de cours (avec glisser-déposer PC/Mobile + menu ⋮)
      for (final matiere in coursesToShow)
        _buildDraggableCourseCard(
          matiere: matiere,
          progProvider: progProvider,
          isDesktop: isDesktop,
          inFolder: activeFolder != null && !isSearching,
          visibleFolders: foldersToShow,
          showNewFolderDrop: showNewFolderDrop,
          showRemoveFromFolderDrop: showRemoveFromFolderDrop,
        ),
    ];

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        // Fil d'Ariane lorsqu'on est à l'intérieur d'un dossier
        if (!isSearching && activeFolder != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
              child: _buildFolderBreadcrumb(activeFolder, coursesToShow.length),
            ),
          ),

        // Bannière "Créer un dossier" hors de la grille pendant un glisser-déposer racine
        if (showNewFolderDrop)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
              child: _NewFolderDropTile(
                dropKey: _newFolderDropKey,
                isDropHovered: _hoveredDropTargetId == 'new_folder',
              ),
            ),
          ),

        // Zone de dépôt "Sortir du dossier" pendant un glissement à l'intérieur d'un dossier
        if (showRemoveFromFolderDrop)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
              child: AnimatedScale(
                scale: _hoveredDropTargetId == 'remove_folder' ? 1.03 : 1.0,
                duration: AppDurations.fast,
                child: AnimatedContainer(
                  key: _removeFromFolderDropKey,
                  duration: AppDurations.fast,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _hoveredDropTargetId == 'remove_folder'
                        ? c.primaryContainer
                        : c.subtleSurface,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(
                      color: _hoveredDropTargetId == 'remove_folder'
                          ? c.primary
                          : c.border,
                      width: _hoveredDropTargetId == 'remove_folder'
                          ? 2.2
                          : 1.2,
                    ),
                    boxShadow: _hoveredDropTargetId == 'remove_folder'
                        ? [
                            BoxShadow(
                              color: c.primary.withValues(alpha: 0.22),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.drive_file_move_rtl_outlined,
                        size: 18,
                        color: _hoveredDropTargetId == 'remove_folder'
                            ? c.primary
                            : c.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.t('courses.folder_drop_remove'),
                        style: context.text.labelMedium?.copyWith(
                          color: _hoveredDropTargetId == 'remove_folder'
                              ? c.primary
                              : c.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Carte "Reprendre" en vue racine uniquement
        if (!isSearching && activeFolder == null && recent != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
              child: _buildResumeCard(context, recent),
            ),
          ),

        // État vide (recherche ou dossier vide)
        if (gridChildren.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 80),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: AppEmptyState(
                  icon: isSearching
                      ? Icons.search_off_rounded
                      : Icons.folder_open_rounded,
                  title: isSearching
                      ? context.t('courses.search_no_results', {
                          'query': _searchQuery.trim(),
                        })
                      : context.t('courses.folder_empty'),
                  subtitle: isSearching
                      ? ''
                      : context.t('courses.folder_empty_sub'),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 80),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: ratio,
              ),
              delegate: SliverChildListDelegate(gridChildren),
            ),
          ),
      ],
    );
  }

  Widget _buildFolderBreadcrumb(CourseFolder folder, int visibleCount) {
    final c = context.colors;
    final folderColor = Color(folder.colorValue);
    final countLabel = visibleCount > 1
        ? context.t('courses.folder_course_many', {'count': '$visibleCount'})
        : context.t('courses.folder_course_one', {'count': '$visibleCount'});

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: () => setState(() => _activeFolderId = null),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_back_rounded,
                    size: 17,
                    color: c.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    context.t('courses.all_courses_crumb'),
                    style: context.text.labelLarge?.copyWith(color: c.primary),
                  ),
                ],
              ),
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: c.textDisabled),
          const SizedBox(width: 4),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: folderColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              folder.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              countLabel,
              style: context.text.labelSmall?.copyWith(color: c.textSecondary),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert_rounded,
              size: 19,
              color: c.textSecondary,
            ),
            onSelected: (v) {
              if (v == 'rename') _showFolderFormDialog(existing: folder);
              if (v == 'delete') _confirmDeleteFolder(folder);
            },
            itemBuilder: (menuCtx) => [
              appPopupMenuItem(
                context: menuCtx,
                value: 'rename',
                icon: Icons.edit_outlined,
                label: menuCtx.tRead('courses.rename_folder_title'),
              ),
              appPopupDivider(menuCtx),
              appPopupMenuItem(
                context: menuCtx,
                value: 'delete',
                icon: Icons.delete_outline_rounded,
                label: menuCtx.tRead('common.delete'),
                destructive: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDraggableCourseCard({
    required Matiere matiere,
    required ProgressionProvider progProvider,
    required bool isDesktop,
    required bool inFolder,
    required List<CourseFolder> visibleFolders,
    required bool showNewFolderDrop,
    required bool showRemoveFromFolderDrop,
  }) {
    final prog = progProvider.getProgressionGlobale(matiere.id);
    final isCustom = ModulesRegistry.isCustomMatiere(matiere.id);
    final isPublic = ModulesRegistry.isPublicCourse(matiere.id);
    final c = context.colors;

    final card = MatiereCard(
      titre: matiere.nom,
      icon: matiere.icone,
      isAvailable: matiere.isAvailable,
      progression: prog,
      isCustom: isCustom,
      isPublic: isPublic,
      matiereId: matiere.id,
      coverImageUrl: matiere.coverImageUrl,
      couleur: matiere.couleur,
      disableLongPress: !isDesktop,
      onTap: () => context.push('/cours/${matiere.id}'),
      onMoveToFolder: () => _showMoveToFolderSheet(matiere.id),
      onRemoveFromFolder: inFolder
          ? () async {
              await context.read<CustomCoursesProvider>().moveCourseToFolder(
                matiere.id,
                null,
              );
              if (mounted) {
                _showSnack(
                  context.tRead('courses.course_removed_from_folder'),
                );
              }
            }
          : null,
      onManageCourse: isCustom
          ? () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ManageCustomCoursePage(matiereId: matiere.id),
              ),
            )
          : null,
      onDeleteCourse: () => _confirmDeleteCourse(matiere),
    );

    final feedback = Material(
      color: Colors.transparent,
      child: Container(
        width: _kDragFeedbackWidth,
        height: _kDragFeedbackHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.elevatedSurface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.primary, width: 1.6),
          boxShadow: AppShadows.desktopDialog(
            isDark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: matiere.couleur.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(matiere.icone, size: 17, color: matiere.couleur),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                matiere.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall?.copyWith(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );

    final draggingChild = Opacity(opacity: 0.35, child: card);

    Offset centeredAnchor(Draggable<Object> _, BuildContext __, Offset ___) =>
        const Offset(_kDragFeedbackWidth / 2, _kDragFeedbackHeight / 2);

    if (isDesktop) {
      return Draggable<String>(
        key: ValueKey('course_${matiere.id}'),
        data: matiere.id,
        dragAnchorStrategy: centeredAnchor,
        onDragStarted: () => setState(() {
          _draggingCourseId = matiere.id;
          _hoveredDropTargetId = null;
        }),
        onDragUpdate: (details) => _updateHoveredDropTarget(
          details.globalPosition,
          visibleFolders,
          showNewFolderDrop,
          showRemoveFromFolderDrop,
        ),
        onDragEnd: (_) => _commitDropIfHovered(matiere.id, visibleFolders),
        feedback: feedback,
        childWhenDragging: draggingChild,
        child: card,
      );
    }

    return LongPressDraggable<String>(
      key: ValueKey('course_${matiere.id}'),
      data: matiere.id,
      delay: const Duration(milliseconds: 240),
      hapticFeedbackOnStart: true,
      dragAnchorStrategy: centeredAnchor,
      onDragStarted: () => setState(() {
        _draggingCourseId = matiere.id;
        _hoveredDropTargetId = null;
      }),
      onDragUpdate: (details) => _updateHoveredDropTarget(
        details.globalPosition,
        visibleFolders,
        showNewFolderDrop,
        showRemoveFromFolderDrop,
      ),
      onDragEnd: (_) => _commitDropIfHovered(matiere.id, visibleFolders),
      feedback: feedback,
      childWhenDragging: draggingChild,
      child: card,
    );
  }

  Widget _buildResumeCard(BuildContext context, Map<String, dynamic> recent) {
    final c = context.colors;
    final matiere = recent['matiere'];
    final notion = recent['notion'];

    return AppCard(
      padding: EdgeInsets.zero,
      highlightColor: c.primary,
      onTap: () => context.push('/cours/${matiere.id}/${notion.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Icon(
                Icons.play_circle_filled_rounded,
                color: c.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppBadge(
                        label: context.t('courses.in_progress').toUpperCase(),
                        tone: AppSemanticTone.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          matiere.nom,
                          style: context.text.bodySmall?.copyWith(
                            fontSize: 11,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notion.titre,
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppButton(
              label: context.t('courses.resume'),
              icon: Icons.arrow_forward_rounded,
              variant: AppButtonVariant.tonal,
              onPressed: () =>
                  context.push('/cours/${matiere.id}/${notion.id}'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _desktopStatRow({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          Text(
            value,
            style: context.text.titleSmall?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _desktopToolTile({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        mouseCursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleSmall?.copyWith(fontSize: 13.5),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openToolsSheet(BuildContext context, bool hasHiddenBuiltins) {
    final c = context.colors;
    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: ctx.tRead('courses.resources_tools'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: c.warning,
                    size: 20,
                  ),
                ),
                title: Text(
                  ctx.tRead('courses.ai_builder'),
                  style: ctx.text.titleSmall,
                ),
                subtitle: Text(
                  ctx.tRead('courses.ai_builder_sheet_sub'),
                  style: ctx.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/course-builder');
                },
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppBrandPalette.aiAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: const Icon(
                    Icons.extension_rounded,
                    color: AppBrandPalette.aiAccent,
                    size: 20,
                  ),
                ),
                title: Text(
                  ctx.tRead('courses.extensions'),
                  style: ctx.text.titleSmall,
                ),
                subtitle: Text(
                  ctx.tRead('courses.extensions_sheet_sub'),
                  style: ctx.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/extensions');
                },
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.info.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(Icons.bar_chart_rounded, color: c.info, size: 20),
                ),
                title: Text(
                  ctx.tRead('courses.progress_report'),
                  style: ctx.text.titleSmall,
                ),
                subtitle: Text(
                  ctx.tRead('courses.progress_sheet_sub'),
                  style: ctx.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/progression');
                },
              ),
              if (hasHiddenBuiltins)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.success.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Icon(
                      Icons.restore_rounded,
                      color: c.success,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    ctx.tRead('courses.restore_builtin_courses'),
                    style: ctx.text.titleSmall,
                  ),
                  subtitle: Text(
                    ctx.tRead('courses.restore_builtin_sub'),
                    style: ctx.text.bodySmall,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final msg = ctx.tRead('courses.builtin_restored_snack');
                    Navigator.pop(ctx);
                    await context
                        .read<CustomCoursesProvider>()
                        .restoreBuiltinCourses();
                    if (mounted) {
                      _showSnack(msg);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickToolChip({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.chip),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 4,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: AppSpacing.xs + 2),
            Text(
              label,
              style: context.text.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStatCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: context.text.titleSmall?.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: context.text.bodySmall?.copyWith(fontSize: 10.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Carte Dossier avec zone de dépôt par recouvrement réel ────────────────────

class _FolderGridCard extends StatelessWidget {
  final CourseFolder folder;
  final int courseCount;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final Key? dropKey;
  final bool isDropHovered;

  const _FolderGridCard({
    super.key,
    required this.folder,
    required this.courseCount,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
    this.dropKey,
    this.isDropHovered = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = Color(folder.colorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final countLabel = courseCount > 1
        ? context.t('courses.folder_course_many', {'count': '$courseCount'})
        : context.t('courses.folder_course_one', {'count': '$courseCount'});

    return AnimatedScale(
      scale: isDropHovered ? 1.05 : 1.0,
      duration: AppDurations.fast,
      child: Material(
        key: dropKey,
        color: isDropHovered ? color.withValues(alpha: 0.16) : c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: isDropHovered ? color : c.border,
                width: isDropHovered ? 2.2 : 1.0,
              ),
              boxShadow: isDropHovered
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: isDark ? 0.34 : 0.24),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : (isDark ? null : AppShadows.cardLight()),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: color.withValues(
                            alpha: isDark ? 0.22 : 0.14,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          isDropHovered
                              ? Icons.folder_open_rounded
                              : Icons.folder_rounded,
                          color: color,
                          size: 28,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        folder.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          fontSize: 13.5,
                          height: 1.2,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            AppRadius.pill,
                          ),
                        ),
                        child: Text(
                          countLabel,
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    onSelected: (v) {
                      if (v == 'rename') onRename();
                      if (v == 'delete') onDelete();
                    },
                    itemBuilder: (menuCtx) => [
                      appPopupMenuItem(
                        context: menuCtx,
                        value: 'rename',
                        icon: Icons.edit_outlined,
                        label: menuCtx.tRead('courses.rename_folder_title'),
                      ),
                      appPopupDivider(menuCtx),
                      appPopupMenuItem(
                        context: menuCtx,
                        value: 'delete',
                        icon: Icons.delete_outline_rounded,
                        label: menuCtx.tRead('common.delete'),
                        destructive: true,
                      ),
                    ],
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.more_vert_rounded,
                        size: 16,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Cible de dépôt "Nouveau dossier" affichée pendant un drag ─────────────────

class _NewFolderDropTile extends StatelessWidget {
  final Key? dropKey;
  final bool isDropHovered;

  const _NewFolderDropTile({this.dropKey, this.isDropHovered = false});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedScale(
      scale: isDropHovered ? 1.03 : 1.0,
      duration: AppDurations.fast,
      child: AnimatedContainer(
        key: dropKey,
        duration: AppDurations.fast,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDropHovered ? c.primaryContainer : c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: isDropHovered ? c.primary : c.border,
            width: isDropHovered ? 2.2 : 1.2,
          ),
          boxShadow: isDropHovered
              ? [
                  BoxShadow(
                    color: c.primary.withValues(alpha: 0.22),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.create_new_folder_rounded,
              size: 18,
              color: isDropHovered ? c.primary : c.textSecondary,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.t('courses.folder_drop_create'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  color: isDropHovered ? c.primary : c.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Page Projets ──────────────────────────────────────────────────────────────

class _ProjetsPage extends StatelessWidget {
  final ProjetsProvider projetsProvider;
  final ProgressionProvider progProvider;
  final double hPad;
  final VoidCallback onRefresh;

  const _ProjetsPage({
    required this.projetsProvider,
    required this.progProvider,
    required this.hPad,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 80),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildCreateProjectCard(context),
        const SizedBox(height: 16),
        if (projetsProvider.projets.isEmpty)
          _buildEmptyProjetState(context)
        else
          ...projetsProvider.projets.asMap().entries.map((entry) {
            final i = entry.key;
            final projet = entry.value;
            final progression = projetsProvider.getProgressionProjet(
              projet,
              progProvider,
            );
            return Padding(
              padding: EdgeInsets.only(
                bottom: i < projetsProvider.projets.length - 1 ? 12 : 0,
              ),
              child: ProjetCard(
                projet: projet,
                progression: progression,
                onTap: () => _openProjet(context, projet),
                onLongPress: projet.isSystem
                    ? null
                    : () => showProjetContextMenu(
                        context,
                        projet: projet,
                        onRefresh: onRefresh,
                      ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCreateProjectCard(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final projetId = await Navigator.push<String?>(
          context,
          MaterialPageRoute(builder: (_) => const CreateProjectWizardPage()),
        );
        if (projetId != null && context.mounted) {
          final projet = context.read<ProjetsProvider>().getProjetById(
            projetId,
          );
          if (projet != null) {
            _openProjet(context, projet);
          }
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: AppBrandPalette.coursGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          boxShadow: [
            BoxShadow(
              color: AppBrandPalette.coursAccent.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppBrandPalette.onGradient.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.create_new_folder_rounded,
                size: 22,
                color: AppBrandPalette.onGradient,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('courses.new_project'),
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppBrandPalette.onGradient,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.t('courses.new_project_sub'),
                    style: context.text.bodySmall?.copyWith(
                      color: AppBrandPalette.onGradientMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppBrandPalette.onGradient,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyProjetState(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppEmptyState(
        icon: Icons.folder_open_rounded,
        title: context.t('courses.no_projects_title'),
        subtitle: context.t('courses.no_projects_sub'),
      ),
    );
  }

  void _openProjet(BuildContext context, Projet projet) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProjetDetailPage(projetId: projet.id)),
    );
  }
}

class _SubTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SubTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.primary : c.textSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 7),
            Text(
              label,
              style: context.text.bodyMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
