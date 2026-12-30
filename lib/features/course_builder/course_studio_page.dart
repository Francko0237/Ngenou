import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/models/exercice.dart';
import '../../core/models/lecon.dart';
import '../../core/models/notion.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/utils/lesson_block_mapper.dart';
import '../../core/utils/lesson_content_parser.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../cours/widgets/lesson_section_card.dart';

String _normalizeObjectif(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'revision':
      return 'revision';
    case 'culture':
      return 'culture';
    default:
      return 'comprehension';
  }
}

(String, IconData, AppSemanticTone) _styleMeta(
  BuildContext context,
  String objectif,
) {
  return switch (objectif) {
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
}

// ─────────────────────────────────────────────────────────────────────────────
// Entry point
// ─────────────────────────────────────────────────────────────────────────────
class CourseStudioPage extends StatefulWidget {
  final String matiereId;
  final String? teacherCourseId;

  const CourseStudioPage({
    super.key,
    required this.matiereId,
    this.teacherCourseId,
  });

  @override
  State<CourseStudioPage> createState() => _CourseStudioPageState();
}

class _CourseStudioPageState extends State<CourseStudioPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  CustomCoursePackage? _pkg;
  late String _objectif;
  late List<Notion> _notions;
  late List<Lecon> _lecons;
  late List<Exercice> _exercices;

  int _selectedLeconIdx = 0;
  String? _selectedNotionId;
  int _desktopViewMode = 0; // 0 = Contenu, 1 = QCM
  bool _isSaving = false;
  bool _isDirty = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadPackage();
  }

  void _loadPackage() {
    final provider = context.read<CustomCoursesProvider>();
    final module = provider.modules
        .where((m) => m.matiere.id == widget.matiereId)
        .firstOrNull;
    if (module == null) {
      _pkg = null;
      _objectif = 'comprehension';
      _notions = [];
      _lecons = [];
      _exercices = [];
      return;
    }
    final raw = jsonDecode(jsonEncode(module.package.toJson()));
    final loaded = CustomCoursePackage.fromJson(raw as Map<String, dynamic>);
    _pkg = loaded;
    _objectif = _normalizeObjectif(loaded.meta.objectif);
    _notions = List.from(loaded.notions);
    _lecons = List.from(loaded.lecons);
    _exercices = List.from(loaded.exercices);
    _selectedLeconIdx = 0;
    _selectedNotionId = _lecons.isNotEmpty
        ? _lecons.first.notionId
        : (_notions.isNotEmpty ? _notions.first.id : null);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  void _setObjectif(String next) {
    if (_objectif == next) return;
    setState(() {
      _objectif = next;
      _isDirty = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tRead('builder_ui.studio_style_changed_hint')),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _selectLecon(int idx) {
    if (idx < 0 || idx >= _lecons.length) return;
    setState(() {
      _selectedLeconIdx = idx;
      _selectedNotionId = _lecons[idx].notionId;
    });
  }

  Future<void> _save() async {
    final pkg = _pkg;
    if (pkg == null) return;
    setState(() => _isSaving = true);
    final updated = CustomCoursePackage(
      schemaVersionValue: pkg.schemaVersionValue,
      meta: pkg.meta.copyWith(objectif: _objectif),
      matiere: pkg.matiere,
      notions: _notions,
      lecons: _lecons,
      exercices: _exercices,
    );
    final provider = context.read<CustomCoursesProvider>();
    final err = await provider.saveEditedPackage(
      updated,
      teacherCourseId: widget.teacherCourseId,
    );
    if (mounted) {
      setState(() {
        _isSaving = false;
        if (err == null) {
          _pkg = updated;
          _isDirty = false;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err == null ? context.tRead('builder_ui.studio_saved') : '❌ $err',
          ),
          backgroundColor: err == null
              ? context.colors.success
              : context.colors.error,
        ),
      );
    }
  }

  void _showStylePickerDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return Dialog(
          backgroundColor: c.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: c.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ctx.t('builder_ui.studio_style_label'),
                    style: ctx.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StyleOptionTile(
                    objectif: 'revision',
                    selected: _objectif == 'revision',
                    onTap: () {
                      Navigator.pop(ctx);
                      _setObjectif('revision');
                    },
                  ),
                  const SizedBox(height: 8),
                  _StyleOptionTile(
                    objectif: 'comprehension',
                    selected: _objectif == 'comprehension',
                    onTap: () {
                      Navigator.pop(ctx);
                      _setObjectif('comprehension');
                    },
                  ),
                  const SizedBox(height: 8),
                  _StyleOptionTile(
                    objectif: 'culture',
                    selected: _objectif == 'culture',
                    onTap: () {
                      Navigator.pop(ctx);
                      _setObjectif('culture');
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = c.primary;
    final isDesktop = context.isDesktop;

    if (_pkg == null) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: Text(context.t('builder_ui.studio_badge')),
          backgroundColor: c.background,
          elevation: 0,
        ),
        body: AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: context.t('lesson_ui.course_not_found'),
          subtitle: context.t('lesson_ui.course_unavailable'),
        ),
      );
    }

    final (styleLabel, styleIcon, styleTone) = _styleMeta(context, _objectif);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.background,
        bottom: isDesktop
            ? PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, color: c.divider),
              )
            : TabBar(
                controller: _tabCtrl,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.list_alt_rounded, size: 19),
                    text: context.t('builder_ui.studio_tab_structure'),
                  ),
                  Tab(
                    icon: Icon(
                      _objectif == 'revision'
                          ? Icons.style_rounded
                          : Icons.visibility_rounded,
                      size: 19,
                    ),
                    text: context.t('builder_ui.studio_tab_content'),
                  ),
                  Tab(
                    icon: const Icon(Icons.quiz_rounded, size: 19),
                    text:
                        '${context.t('builder_ui.studio_tab_qcm')} (${_exercices.length})',
                  ),
                ],
                labelColor: accent,
                unselectedLabelColor: c.textSecondary,
                indicatorColor: accent,
              ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: c.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_note_rounded, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    context.t('builder_ui.studio_badge'),
                    style: context.text.labelMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _pkg!.matiere.nom,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall?.copyWith(
                  fontSize: 15,
                  color: c.textPrimary,
                ),
              ),
            ),
            if (!isDesktop) ...[
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _showStylePickerDialog,
                child: AppBadge(
                  label: _objectif == 'revision'
                      ? 'Flash'
                      : (_objectif == 'culture' ? 'Culture' : 'A→Z'),
                  icon: styleIcon,
                  tone: styleTone,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (isDesktop)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _showStylePickerDialog,
                  child: AppBadge(
                    label: styleLabel,
                    icon: styleIcon,
                    tone: styleTone,
                  ),
                ),
              ),
            ),
          if (_isDirty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: _isSaving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.success,
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: c.success,
                          foregroundColor: c.onPrimary,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.save_rounded, size: 17),
                        label: Text(context.t('builder_ui.studio_save_btn')),
                      ),
              ),
            ),
        ],
      ),
      body: isDesktop
          ? _buildDesktopWorkspace(context)
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _StructureTab(
                  notions: _notions,
                  lecons: _lecons,
                  objectif: _objectif,
                  onObjectifChanged: _setObjectif,
                  selectedLeconIdx: _selectedLeconIdx,
                  onSelectLecon: (idx) {
                    _selectLecon(idx);
                    _tabCtrl.animateTo(1);
                  },
                  onChanged: () {
                    setState(() {});
                    _markDirty();
                  },
                ),
                _ContentWorkspace(
                  notions: _notions,
                  lecons: _lecons,
                  courseObjectif: _objectif,
                  selectedLeconIdx: _selectedLeconIdx,
                  onSelectLecon: _selectLecon,
                  isDesktopWorkspace: false,
                  onLeconUpdated: (idx, updated) {
                    setState(() => _lecons[idx] = updated);
                    _markDirty();
                  },
                ),
                _QcmEditorTab(
                  notions: _notions,
                  exercices: _exercices,
                  initialNotionId: null,
                  courseObjectif: _objectif,
                  isDesktopWorkspace: false,
                  onChanged: () {
                    setState(() {});
                    _markDirty();
                  },
                ),
              ],
            ),
    );
  }

  Widget _buildDesktopWorkspace(BuildContext context) {
    final c = context.colors;
    final activeLecon = _lecons.isNotEmpty
        ? _lecons[_selectedLeconIdx.clamp(0, _lecons.length - 1)]
        : null;
    final activeNotion = activeLecon != null
        ? _notions.where((n) => n.id == activeLecon.notionId).firstOrNull
        : null;
    final qcmCountForActive = activeNotion == null
        ? _exercices.length
        : _exercices.where((e) => e.notionId == activeNotion.id).length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Sidebar gauche : Style + Arbre chapitres/leçons ────────────────
        Container(
          width: 316,
          decoration: BoxDecoration(
            color: c.cardSurface,
            border: Border(right: BorderSide(color: c.divider)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sélecteur de style du cours
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('builder_ui.studio_style_label').toUpperCase(),
                      style: context.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _StyleOptionTile(
                      objectif: 'revision',
                      selected: _objectif == 'revision',
                      compact: true,
                      onTap: () => _setObjectif('revision'),
                    ),
                    const SizedBox(height: 6),
                    _StyleOptionTile(
                      objectif: 'comprehension',
                      selected: _objectif == 'comprehension',
                      compact: true,
                      onTap: () => _setObjectif('comprehension'),
                    ),
                    const SizedBox(height: 6),
                    _StyleOptionTile(
                      objectif: 'culture',
                      selected: _objectif == 'culture',
                      compact: true,
                      onTap: () => _setObjectif('culture'),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: c.divider),
              // Arbre structure
              Expanded(
                child: _StructureTab(
                  notions: _notions,
                  lecons: _lecons,
                  objectif: _objectif,
                  showStyleSelector: false,
                  selectedLeconIdx: _selectedLeconIdx,
                  onSelectLecon: _selectLecon,
                  onChanged: () {
                    setState(() {});
                    _markDirty();
                  },
                ),
              ),
            ],
          ),
        ),

        // ── Workspace principal droit ───────────────────────────────────────
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barre d'outils contextuelle
              Container(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
                decoration: BoxDecoration(
                  color: c.cardSurface.withValues(alpha: 0.7),
                  border: Border(bottom: BorderSide(color: c.divider)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (activeNotion != null)
                            Text(
                              activeNotion.titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          Text(
                            activeLecon?.titre ?? _pkg!.matiere.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment<int>(
                          value: 0,
                          icon: Icon(
                            _objectif == 'revision'
                                ? Icons.style_rounded
                                : Icons.article_outlined,
                            size: 16,
                          ),
                          label: Text(context.t('builder_ui.studio_tab_content')),
                        ),
                        ButtonSegment<int>(
                          value: 1,
                          icon: const Icon(Icons.quiz_outlined, size: 16),
                          label: Text(
                            '${context.t('builder_ui.studio_tab_qcm')} ($qcmCountForActive)',
                          ),
                        ),
                      ],
                      selected: {_desktopViewMode},
                      onSelectionChanged: (s) =>
                          setState(() => _desktopViewMode = s.first),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _desktopViewMode == 0
                    ? _ContentWorkspace(
                        notions: _notions,
                        lecons: _lecons,
                        courseObjectif: _objectif,
                        selectedLeconIdx: _selectedLeconIdx,
                        onSelectLecon: _selectLecon,
                        isDesktopWorkspace: true,
                        onLeconUpdated: (idx, updated) {
                          setState(() => _lecons[idx] = updated);
                          _markDirty();
                        },
                      )
                    : _QcmEditorTab(
                        notions: _notions,
                        exercices: _exercices,
                        initialNotionId: _selectedNotionId,
                        courseObjectif: _objectif,
                        isDesktopWorkspace: true,
                        onChanged: () {
                          setState(() {});
                          _markDirty();
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sélecteur de style du cours (Révision / Comprendre / Culture)
// ─────────────────────────────────────────────────────────────────────────────
class _StyleOptionTile extends StatelessWidget {
  final String objectif;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _StyleOptionTile({
    required this.objectif,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (label, icon, tone) = _styleMeta(context, objectif);
    final accent = switch (tone) {
      AppSemanticTone.warning => c.warning,
      AppSemanticTone.info => c.info,
      _ => c.primary,
    };

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 9 : 12,
        ),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : c.subtleSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: compact ? 17 : 20, color: selected ? accent : c.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge?.copyWith(
                  fontSize: compact ? 12.5 : 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? accent : c.textPrimary,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 16, color: accent),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 1 – Structure (chapitres, leçons & style sur mobile)
// ─────────────────────────────────────────────────────────────────────────────
class _StructureTab extends StatefulWidget {
  final List<Notion> notions;
  final List<Lecon> lecons;
  final String objectif;
  final ValueChanged<String>? onObjectifChanged;
  final bool showStyleSelector;
  final int selectedLeconIdx;
  final ValueChanged<int> onSelectLecon;
  final VoidCallback onChanged;

  const _StructureTab({
    required this.notions,
    required this.lecons,
    required this.objectif,
    this.onObjectifChanged,
    this.showStyleSelector = true,
    required this.selectedLeconIdx,
    required this.onSelectLecon,
    required this.onChanged,
  });

  @override
  State<_StructureTab> createState() => _StructureTabState();
}

class _StructureTabState extends State<_StructureTab> {
  void _renameNotion(int idx) {
    final ctrl = TextEditingController(text: widget.notions[idx].titre);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('builder_ui.rename_chapter_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: ctx.t('builder_ui.chapter_title_label'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () {
              final n = widget.notions[idx];
              widget.notions[idx] = Notion(
                id: n.id,
                matiereId: n.matiereId,
                titre: ctrl.text.trim().isEmpty ? n.titre : ctrl.text.trim(),
                niveau: n.niveau,
                description: n.description,
                section: n.section,
                contexte: n.contexte,
              );
              widget.onChanged();
              Navigator.pop(ctx);
            },
            child: Text(ctx.t('builder_ui.ok')),
          ),
        ],
      ),
    );
  }

  void _renameLecon(int idx) {
    final ctrl = TextEditingController(text: widget.lecons[idx].titre);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('builder_ui.rename_lesson_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: ctx.t('builder_ui.lesson_title_label'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () {
              final l = widget.lecons[idx];
              widget.lecons[idx] = Lecon(
                id: l.id,
                notionId: l.notionId,
                titre: ctrl.text.trim().isEmpty ? l.titre : ctrl.text.trim(),
                contenu: l.contenu,
                explicationDetaillee: l.explicationDetaillee,
              );
              widget.onChanged();
              Navigator.pop(ctx);
            },
            child: Text(ctx.t('builder_ui.ok')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (widget.showStyleSelector && widget.onObjectifChanged != null) ...[
          Text(
            context.t('builder_ui.studio_style_label').toUpperCase(),
            style: context.text.labelSmall?.copyWith(
              color: c.textSecondary,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _StyleOptionTile(
            objectif: 'revision',
            selected: widget.objectif == 'revision',
            compact: true,
            onTap: () => widget.onObjectifChanged!('revision'),
          ),
          const SizedBox(height: 6),
          _StyleOptionTile(
            objectif: 'comprehension',
            selected: widget.objectif == 'comprehension',
            compact: true,
            onTap: () => widget.onObjectifChanged!('comprehension'),
          ),
          const SizedBox(height: 6),
          _StyleOptionTile(
            objectif: 'culture',
            selected: widget.objectif == 'culture',
            compact: true,
            onTap: () => widget.onObjectifChanged!('culture'),
          ),
          const SizedBox(height: 18),
        ],
        for (int ni = 0; ni < widget.notions.length; ni++) ...[
          _ChapterRow(
            notion: widget.notions[ni],
            onRename: () => _renameNotion(ni),
            onMoveUp: ni > 0
                ? () {
                    final tmp = widget.notions[ni];
                    widget.notions[ni] = widget.notions[ni - 1];
                    widget.notions[ni - 1] = tmp;
                    widget.onChanged();
                    setState(() {});
                  }
                : null,
            onMoveDown: ni < widget.notions.length - 1
                ? () {
                    final tmp = widget.notions[ni];
                    widget.notions[ni] = widget.notions[ni + 1];
                    widget.notions[ni + 1] = tmp;
                    widget.onChanged();
                    setState(() {});
                  }
                : null,
          ),
          const SizedBox(height: 6),
          ...widget.lecons
              .where((l) => l.notionId == widget.notions[ni].id)
              .map((l) {
                final globalIdx = widget.lecons.indexOf(l);
                final isSelected = globalIdx == widget.selectedLeconIdx;
                return Padding(
                  padding: const EdgeInsets.only(left: 14, bottom: 5),
                  child: _LessonRow(
                    lecon: l,
                    isSelected: isSelected,
                    onTap: () => widget.onSelectLecon(globalIdx),
                    onRename: () => _renameLecon(globalIdx),
                    onMoveUp: globalIdx > 0
                        ? () {
                            final tmp = widget.lecons[globalIdx];
                            widget.lecons[globalIdx] =
                                widget.lecons[globalIdx - 1];
                            widget.lecons[globalIdx - 1] = tmp;
                            widget.onChanged();
                            setState(() {});
                          }
                        : null,
                    onMoveDown: globalIdx < widget.lecons.length - 1
                        ? () {
                            final tmp = widget.lecons[globalIdx];
                            widget.lecons[globalIdx] =
                                widget.lecons[globalIdx + 1];
                            widget.lecons[globalIdx + 1] = tmp;
                            widget.onChanged();
                            setState(() {});
                          }
                        : null,
                  ),
                );
              }),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ChapterRow extends StatelessWidget {
  final Notion notion;
  final VoidCallback onRename;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  const _ChapterRow({
    required this.notion,
    required this.onRename,
    this.onMoveUp,
    this.onMoveDown,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.primary.withValues(alpha: 0.25)),
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: Icon(Icons.folder_rounded, color: c.primary, size: 19),
        title: Text(
          notion.titre,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
            fontSize: 13,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onMoveUp != null)
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_upward_rounded, size: 15),
                tooltip: context.t('builder_ui.move_up'),
                onPressed: onMoveUp,
              ),
            if (onMoveDown != null)
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_downward_rounded, size: 15),
                tooltip: context.t('builder_ui.move_down'),
                onPressed: onMoveDown,
              ),
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.edit_rounded, color: c.primary, size: 15),
              tooltip: context.t('builder_ui.rename'),
              onPressed: onRename,
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  final Lecon lecon;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  const _LessonRow({
    required this.lecon,
    required this.isSelected,
    required this.onTap,
    required this.onRename,
    this.onMoveUp,
    this.onMoveDown,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: isSelected ? c.primaryContainer : c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: isSelected ? c.primary : c.border,
          width: isSelected ? 1.4 : 1,
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: onTap,
        contentPadding: const EdgeInsets.only(left: 10, right: 4),
        leading: Icon(
          Icons.article_rounded,
          color: isSelected ? c.primary : c.textSecondary,
          size: 17,
        ),
        title: Text(
          lecon.titre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? c.primary : c.textPrimary,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onMoveUp != null)
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_upward_rounded, size: 14),
                tooltip: context.t('builder_ui.move_up'),
                onPressed: onMoveUp,
              ),
            if (onMoveDown != null)
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_downward_rounded, size: 14),
                tooltip: context.t('builder_ui.move_down'),
                onPressed: onMoveDown,
              ),
            IconButton(
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.edit_rounded, color: c.primary, size: 14),
              tooltip: context.t('builder_ui.rename'),
              onPressed: onRename,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 2 – Content Workspace (adapté au style : Flashcards / Culture / A→Z)
// ─────────────────────────────────────────────────────────────────────────────
class _ContentWorkspace extends StatefulWidget {
  final List<Notion> notions;
  final List<Lecon> lecons;
  final String courseObjectif;
  final int selectedLeconIdx;
  final ValueChanged<int> onSelectLecon;
  final bool isDesktopWorkspace;
  final void Function(int leconIdx, Lecon updated) onLeconUpdated;

  const _ContentWorkspace({
    required this.notions,
    required this.lecons,
    required this.courseObjectif,
    required this.selectedLeconIdx,
    required this.onSelectLecon,
    required this.isDesktopWorkspace,
    required this.onLeconUpdated,
  });

  @override
  State<_ContentWorkspace> createState() => _ContentWorkspaceState();
}

class _ContentWorkspaceState extends State<_ContentWorkspace> {
  late List<_EditableSection> _sections;
  final Set<int> _flippedPreview = {};

  @override
  void initState() {
    super.initState();
    _rebuildSections();
  }

  @override
  void didUpdateWidget(covariant _ContentWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedLeconIdx != widget.selectedLeconIdx ||
        oldWidget.lecons != widget.lecons) {
      _rebuildSections();
    }
  }

  void _rebuildSections() {
    _flippedPreview.clear();
    if (widget.lecons.isEmpty) {
      _sections = [];
      return;
    }
    final safeIdx = widget.selectedLeconIdx.clamp(0, widget.lecons.length - 1);
    final lecon = widget.lecons[safeIdx];
    final parsed = LessonContentParser.parse(
      lecon.contenu,
      fallbackTitle: lecon.titre,
    );
    _sections = parsed
        .map(
          (s) => _EditableSection(
            title: s.title,
            bodyText: s.bodyText,
            reveals: s.reveals,
            blockType: s.blockType,
          ),
        )
        .toList();
  }

  String _buildContenu() {
    final buf = StringBuffer();
    for (final s in _sections) {
      buf.writeln('### ${s.title}');
      if (s.bodyText.trim().isNotEmpty) {
        buf.writeln(s.bodyText.trim());
      }
      for (final r in s.reveals) {
        buf.writeln('> ? ${r.title}');
        for (final line in r.content.split('\n')) {
          buf.writeln('> $line');
        }
      }
      buf.writeln();
    }
    return buf.toString().trim();
  }

  void _commitEdits() {
    final safeIdx = widget.selectedLeconIdx.clamp(0, widget.lecons.length - 1);
    final l = widget.lecons[safeIdx];
    final newContenu = _buildContenu();
    if (newContenu != l.contenu) {
      final updated = Lecon(
        id: l.id,
        notionId: l.notionId,
        titre: l.titre,
        contenu: newContenu,
        explicationDetaillee: l.explicationDetaillee,
      );
      widget.onLeconUpdated(safeIdx, updated);
    }
  }

  Future<void> _openEditor(int sectionIdx, {bool isNew = false}) async {
    final initial = isNew
        ? _EditableSection(
            title: '',
            bodyText: '',
            blockType: LessonBlockType.definition,
          )
        : _sections[sectionIdx];

    final _EditableSection? result;
    if (context.isDesktop) {
      result = await showDialog<_EditableSection>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: context.colors.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: context.colors.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
            child: _SectionEditorSheet(
              section: initial,
              courseObjectif: widget.courseObjectif,
              isDialog: true,
            ),
          ),
        ),
      );
    } else {
      result = await showAppModalBottomSheet<_EditableSection>(
        context: context,
        builder: (_) => _SectionEditorSheet(
          section: initial,
          courseObjectif: widget.courseObjectif,
          isDialog: false,
        ),
      );
    }

    if (result != null && mounted) {
      setState(() {
        if (isNew) {
          _sections.add(result!);
        } else {
          _sections[sectionIdx] = result!;
        }
      });
      _commitEdits();
    }
  }

  Future<void> _deleteSection(int idx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('common.delete')),
        content: Text(ctx.t('builder_ui.studio_delete_section_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: ctx.colors.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('common.delete')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _sections.removeAt(idx);
        _flippedPreview.remove(idx);
      });
      _commitEdits();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (widget.lecons.isEmpty) {
      return Center(child: Text(context.t('builder_ui.no_lessons')));
    }

    final isRevision = widget.courseObjectif == 'revision';
    final addLabel = isRevision
        ? context.t('builder_ui.studio_add_flashcard')
        : context.t('builder_ui.studio_add_section');

    return Column(
      children: [
        // Lesson picker chips (mobile seulement — sur PC c'est dans la sidebar)
        if (!widget.isDesktopWorkspace)
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: widget.lecons.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final selected = i == widget.selectedLeconIdx;
                return GestureDetector(
                  onTap: () => widget.onSelectLecon(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? c.primary : c.cardSurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected
                            ? c.primary
                            : c.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      widget.lecons[i].titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? c.onPrimary : c.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

        // Barre d'action + astuce style
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          color: c.primary.withValues(alpha: 0.06),
          child: Row(
            children: [
              Icon(
                isRevision ? Icons.style_rounded : Icons.edit_note_rounded,
                size: 16,
                color: c.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isRevision
                      ? context.t('builder_ui.studio_flashcard_mode_hint')
                      : context.t('builder_ui.double_tap_hint'),
                  style: context.text.bodySmall?.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                onPressed: () => _openEditor(-1, isNew: true),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(addLabel),
              ),
            ],
          ),
        ),

        // Liste / Grille des sections ou flashcards
        Expanded(
          child: _sections.isEmpty
              ? AppEmptyState(
                  icon: isRevision ? Icons.style_outlined : Icons.article_outlined,
                  title: context.t('builder_ui.no_content'),
                  subtitle: addLabel,
                  actionLabel: addLabel,
                  onAction: () => _openEditor(-1, isNew: true),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final useGrid =
                        isRevision && constraints.maxWidth >= 740;
                    final hPad = widget.isDesktopWorkspace ? 24.0 : 12.0;

                    if (useGrid) {
                      return ListView(
                        padding: EdgeInsets.all(hPad),
                        children: [
                          for (var i = 0; i < _sections.length; i += 2)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _buildFlashcardStudioCard(i),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: i + 1 < _sections.length
                                        ? _buildFlashcardStudioCard(i + 1)
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    }

                    return ListView.builder(
                      padding: EdgeInsets.all(hPad),
                      itemCount: _sections.length,
                      itemBuilder: (ctx, i) {
                        if (isRevision) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildFlashcardStudioCard(i),
                          );
                        }
                        final s = _sections[i];
                        final rendered = LessonSection(
                          title: s.title,
                          blockType: s.blockType,
                          bodyLines: s.bodyText.split('\n'),
                          reveals: s.reveals,
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _EditableSectionCardFrame(
                            index: i,
                            onEdit: () => _openEditor(i),
                            onDelete: () => _deleteSection(i),
                            child: LessonSectionCard(
                              section: rendered,
                              isActive: true,
                              courseObjectif: widget.courseObjectif,
                              isDesktopLayout: widget.isDesktopWorkspace,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFlashcardStudioCard(int idx) {
    final c = context.colors;
    final s = _sections[idx];
    final showBackOnly = _flippedPreview.contains(idx);

    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => _openEditor(idx),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barre entête Flashcard
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              color: c.warning.withValues(alpha: 0.10),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.card - 1),
              ),
              border: Border(bottom: BorderSide(color: c.divider)),
            ),
            child: Row(
              children: [
                AppBadge(
                  label: '#${idx + 1} Flashcard',
                  icon: Icons.bolt_rounded,
                  tone: AppSemanticTone.warning,
                ),
                const Spacer(),
                IconButton(
                  tooltip: context.t('builder_ui.studio_flashcard_flip_preview'),
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.flip_rounded,
                    size: 17,
                    color: showBackOnly ? c.success : c.textSecondary,
                  ),
                  onPressed: () {
                    setState(() {
                      if (showBackOnly) {
                        _flippedPreview.remove(idx);
                      } else {
                        _flippedPreview.add(idx);
                      }
                    });
                  },
                ),
                IconButton(
                  tooltip: context.t('common.edit'),
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.edit_rounded, size: 17, color: c.primary),
                  onPressed: () => _openEditor(idx),
                ),
                IconButton(
                  tooltip: context.t('common.delete'),
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.delete_outline_rounded, size: 17, color: c.error),
                  onPressed: () => _deleteSection(idx),
                ),
              ],
            ),
          ),
          // Recto / Verso
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!showBackOnly) ...[
                  Text(
                    context.t('flashcards.front_label').toUpperCase(),
                    style: context.text.labelSmall?.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.title,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: c.divider),
                  const SizedBox(height: 10),
                ],
                Text(
                  context.t('flashcards.back_label').toUpperCase(),
                  style: context.text.labelSmall?.copyWith(
                    color: c.success,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.bodyText.trim().isEmpty
                      ? '—'
                      : s.bodyText.trim(),
                  maxLines: showBackOnly ? 10 : 5,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textPrimary,
                    height: 1.45,
                  ),
                ),
                if (s.reveals.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: s.reveals
                        .map(
                          (r) => AppBadge(
                            label: r.title,
                            icon: Icons.lightbulb_outline_rounded,
                            tone: AppSemanticTone.warning,
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditableSectionCardFrame extends StatelessWidget {
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget child;

  const _EditableSectionCardFrame({
    required this.index,
    required this.onEdit,
    required this.onDelete,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.card - 1),
              ),
              border: Border(bottom: BorderSide(color: c.divider)),
            ),
            child: Row(
              children: [
                Text(
                  'Section ${index + 1}',
                  style: context.text.labelMedium?.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onEdit,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: Text(context.t('common.edit')),
                ),
                IconButton(
                  tooltip: context.t('common.delete'),
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.delete_outline_rounded, size: 17, color: c.error),
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
          GestureDetector(onDoubleTap: onEdit, child: child),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 3 – Éditeur de QCM Flashcards
// ─────────────────────────────────────────────────────────────────────────────
class _QcmEditorTab extends StatefulWidget {
  final List<Notion> notions;
  final List<Exercice> exercices;
  final String? initialNotionId;
  final String courseObjectif;
  final bool isDesktopWorkspace;
  final VoidCallback onChanged;

  const _QcmEditorTab({
    required this.notions,
    required this.exercices,
    this.initialNotionId,
    required this.courseObjectif,
    required this.isDesktopWorkspace,
    required this.onChanged,
  });

  @override
  State<_QcmEditorTab> createState() => _QcmEditorTabState();
}

class _QcmEditorTabState extends State<_QcmEditorTab> {
  String? _filterNotionId;

  @override
  void initState() {
    super.initState();
    _filterNotionId = widget.initialNotionId;
  }

  @override
  void didUpdateWidget(covariant _QcmEditorTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialNotionId != widget.initialNotionId &&
        widget.initialNotionId != null) {
      _filterNotionId = widget.initialNotionId;
    }
  }

  Future<void> _openQcmDialog({int? editIndex}) async {
    final existing = editIndex != null ? widget.exercices[editIndex] : null;
    final defaultNotionId = existing?.notionId ??
        _filterNotionId ??
        (widget.notions.isNotEmpty ? widget.notions.first.id : '');

    final qCtrl = TextEditingController(text: existing?.question ?? '');
    final expCtrl = TextEditingController(text: existing?.explication ?? '');
    final initialOpts = existing != null && existing.options.isNotEmpty
        ? List<String>.from(existing.options)
        : ['', '', '', ''];
    while (initialOpts.length < 4) {
      initialOpts.add('');
    }
    final optCtrls = initialOpts
        .take(4)
        .map((t) => TextEditingController(text: t))
        .toList();
    int correctIdx = existing?.bonneReponseIndex ?? 0;
    String selectedNotionId = defaultNotionId;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            backgroundColor: c.cardSurface,
            title: Text(
              existing == null
                  ? ctx.t('builder_ui.studio_qcm_add_title')
                  : ctx.t('builder_ui.studio_qcm_edit_title'),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 560,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.notions.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: widget.notions.any((n) => n.id == selectedNotionId)
                            ? selectedNotionId
                            : widget.notions.first.id,
                        decoration: InputDecoration(
                          labelText: ctx.t('builder_ui.studio_qcm_chapter_label'),
                          border: const OutlineInputBorder(),
                        ),
                        items: widget.notions
                            .map(
                              (n) => DropdownMenuItem(
                                value: n.id,
                                child: Text(
                                  n.titre,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDlg(() => selectedNotionId = v);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: qCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: ctx.t('builder_ui.studio_qcm_question_label'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      ctx.t('builder_ui.studio_qcm_correct_hint'),
                      style: ctx.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    RadioGroup<int>(
                      groupValue: correctIdx,
                      onChanged: (v) {
                        if (v != null) setDlg(() => correctIdx = v);
                      },
                      child: Column(
                        children: List.generate(4, (i) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Radio<int>(value: i, activeColor: c.success),
                                Expanded(
                                  child: TextField(
                                    controller: optCtrls[i],
                                    decoration: InputDecoration(
                                      labelText: ctx.t(
                                        'builder_ui.studio_qcm_option_label',
                                        {'letter': String.fromCharCode(65 + i)},
                                      ),
                                      isDense: true,
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: expCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText:
                            ctx.t('builder_ui.studio_qcm_explanation_label'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.t('common.cancel')),
              ),
              FilledButton(
                onPressed: () {
                  final opts = optCtrls
                      .map((ct) => ct.text.trim())
                      .where((t) => t.isNotEmpty)
                      .toList();
                  if (qCtrl.text.trim().isEmpty || opts.length < 2) return;
                  Navigator.pop(ctx, true);
                },
                child: Text(ctx.t('common.save')),
              ),
            ],
          ),
        );
      },
    );

    if (saved == true && mounted) {
      final nonEmptyPairs = <({int origIdx, String text})>[];
      for (var i = 0; i < 4; i++) {
        final t = optCtrls[i].text.trim();
        if (t.isNotEmpty) nonEmptyPairs.add((origIdx: i, text: t));
      }
      var mappedCorrect = nonEmptyPairs.indexWhere(
        (p) => p.origIdx == correctIdx,
      );
      if (mappedCorrect < 0) mappedCorrect = 0;

      final newEx = Exercice(
        id: existing?.id ?? 'ex_${DateTime.now().millisecondsSinceEpoch}',
        notionId: selectedNotionId,
        type: TypeExercice.qcm,
        question: qCtrl.text.trim(),
        options: nonEmptyPairs.map((p) => p.text).toList(),
        bonneReponseIndex: mappedCorrect,
        explication: expCtrl.text.trim().isEmpty ? null : expCtrl.text.trim(),
      );

      setState(() {
        if (editIndex != null) {
          widget.exercices[editIndex] = newEx;
        } else {
          widget.exercices.add(newEx);
        }
      });
      widget.onChanged();
    }

    qCtrl.dispose();
    expCtrl.dispose();
    for (final ct in optCtrls) {
      ct.dispose();
    }
  }

  Future<void> _deleteQcm(int globalIdx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('common.delete')),
        content: Text(ctx.t('builder_ui.studio_delete_qcm_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: ctx.colors.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('common.delete')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() => widget.exercices.removeAt(globalIdx));
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filtered = <int>[];
    for (var i = 0; i < widget.exercices.length; i++) {
      final ex = widget.exercices[i];
      if (ex.type != TypeExercice.qcm) continue;
      if (_filterNotionId != null && ex.notionId != _filterNotionId) continue;
      filtered.add(i);
    }

    return Column(
      children: [
        // Filtre chapitre + bouton Ajouter QCM
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(
            color: c.cardSurface,
            border: Border(bottom: BorderSide(color: c.divider)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: AppChip(
                          label: context.t('builder_ui.studio_qcm_all_chapters'),
                          selected: _filterNotionId == null,
                          showCheck: false,
                          onTap: () => setState(() => _filterNotionId = null),
                        ),
                      ),
                      ...widget.notions.map(
                        (n) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: AppChip(
                            label: n.titre,
                            selected: _filterNotionId == n.id,
                            showCheck: false,
                            onTap: () =>
                                setState(() => _filterNotionId = n.id),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _openQcmDialog(),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(context.t('builder_ui.studio_add_qcm')),
              ),
            ],
          ),
        ),

        Expanded(
          child: filtered.isEmpty
              ? AppEmptyState(
                  icon: Icons.quiz_outlined,
                  title: context.t('builder_ui.studio_qcm_empty'),
                  subtitle: context.t('builder_ui.studio_add_qcm'),
                  actionLabel: context.t('builder_ui.studio_add_qcm'),
                  onAction: () => _openQcmDialog(),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final useGrid = constraints.maxWidth >= 820;
                    final pad = widget.isDesktopWorkspace ? 24.0 : 12.0;

                    if (useGrid) {
                      return ListView(
                        padding: EdgeInsets.all(pad),
                        children: [
                          for (var i = 0; i < filtered.length; i += 2)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _buildQcmCard(filtered[i]),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: i + 1 < filtered.length
                                        ? _buildQcmCard(filtered[i + 1])
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    }

                    return ListView.builder(
                      padding: EdgeInsets.all(pad),
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildQcmCard(filtered[idx]),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildQcmCard(int globalIdx) {
    final c = context.colors;
    final ex = widget.exercices[globalIdx];
    final notionTitle = widget.notions
        .where((n) => n.id == ex.notionId)
        .firstOrNull
        ?.titre;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(
                label: 'QCM ${globalIdx + 1}',
                icon: Icons.style_rounded,
                tone: widget.courseObjectif == 'revision'
                    ? AppSemanticTone.warning
                    : AppSemanticTone.primary,
              ),
              if (notionTitle != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    notionTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.edit_rounded, size: 17, color: c.primary),
                onPressed: () => _openQcmDialog(editIndex: globalIdx),
              ),
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: c.error,
                ),
                onPressed: () => _deleteQcm(globalIdx),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            ex.question,
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < ex.options.length; i++)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: i == ex.bonneReponseIndex
                    ? c.success.withValues(alpha: 0.14)
                    : c.subtleSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: i == ex.bonneReponseIndex ? c.success : c.border,
                ),
              ),
              child: Row(
                children: [
                  Text(
                    '${String.fromCharCode(65 + i)}.',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: i == ex.bonneReponseIndex
                          ? c.success
                          : c.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ex.options[i],
                      style: context.text.bodySmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: i == ex.bonneReponseIndex
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (i == ex.bonneReponseIndex)
                    Icon(Icons.check_circle_rounded, size: 16, color: c.success),
                ],
              ),
            ),
          if (ex.explication != null && ex.explication!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              ex.explication!,
              style: context.text.bodySmall?.copyWith(
                color: c.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mutable section data
// ─────────────────────────────────────────────────────────────────────────────
class _EditableSection {
  String title;
  String bodyText;
  final List<RevealBlock> reveals;
  final LessonBlockType blockType;

  _EditableSection({
    required this.title,
    required this.bodyText,
    List<RevealBlock>? reveals,
    required this.blockType,
  }) : reveals = reveals ?? [];
}

// ─────────────────────────────────────────────────────────────────────────────
// Dialog (PC) / Bottom sheet (Mobile) éditeur d'une section ou flashcard
// ─────────────────────────────────────────────────────────────────────────────
class _SectionEditorSheet extends StatefulWidget {
  final _EditableSection section;
  final String courseObjectif;
  final bool isDialog;

  const _SectionEditorSheet({
    required this.section,
    required this.courseObjectif,
    required this.isDialog,
  });

  @override
  State<_SectionEditorSheet> createState() => _SectionEditorSheetState();
}

class _SectionEditorSheetState extends State<_SectionEditorSheet> {
  late TextEditingController _titleCtrl;
  late TextEditingController _bodyCtrl;
  late List<RevealBlock> _reveals;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.section.title);
    _bodyCtrl = TextEditingController(text: widget.section.bodyText);
    _reveals = List.from(widget.section.reveals);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _insertSnippet(String snippet) {
    final sel = _bodyCtrl.selection;
    final text = _bodyCtrl.text;
    final start = sel.start < 0 ? text.length : sel.start;
    final end = sel.end < 0 ? text.length : sel.end;
    _bodyCtrl.value = TextEditingValue(
      text: text.replaceRange(start, end, snippet),
      selection: TextSelection.collapsed(offset: start + snippet.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mq = MediaQuery.of(context);
    final isRevision = widget.courseObjectif == 'revision';
    final isCulture = widget.courseObjectif == 'culture';

    final titleLabel = isRevision
        ? context.t('builder_ui.studio_flashcard_front_label')
        : isCulture
        ? context.t('builder_ui.studio_culture_title_label')
        : context.t('builder_ui.section_title_label');
    final bodyHint = isRevision
        ? context.t('builder_ui.studio_flashcard_back_hint')
        : isCulture
        ? context.t('builder_ui.studio_culture_body_hint')
        : context.t('builder_ui.section_content_hint');
    final revealHeader = isRevision
        ? context.t('builder_ui.studio_revision_reveal_header')
        : context.t('builder_ui.reveal_header');

    final inner = Column(
      children: [
        if (!widget.isDialog)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        // Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(
                isRevision ? Icons.style_rounded : Icons.edit_note_rounded,
                color: c.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isRevision
                      ? context.t('builder_ui.studio_add_flashcard')
                      : context.t('builder_ui.edit_section_title'),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.t('common.cancel')),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: () {
                  final nextTitle = _titleCtrl.text.trim();
                  if (nextTitle.isEmpty && widget.section.title.isEmpty) {
                    return;
                  }
                  Navigator.pop(
                    context,
                    _EditableSection(
                      title: nextTitle.isNotEmpty
                          ? nextTitle
                          : widget.section.title,
                      bodyText: _bodyCtrl.text,
                      reveals: List.from(_reveals),
                      blockType: widget.section.blockType,
                    ),
                  );
                },
                child: Text(context.t('builder_ui.apply')),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: c.divider),

        // Title field
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: TextField(
            controller: _titleCtrl,
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              labelText: titleLabel,
              prefixIcon: Icon(
                isRevision ? Icons.psychology_rounded : Icons.title_rounded,
                color: c.primary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),

        // Toolbar
        Container(
          color: c.subtleSurface,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                _ToolBtn(
                  label: context.t('builder_ui.tool_example'),
                  icon: Icons.lightbulb_outline_rounded,
                  onTap: () => _insertSnippet(
                    context.tRead('builder_ui.snippet_example'),
                  ),
                  color: c.warning,
                ),
                _ToolBtn(
                  label: context.t('builder_ui.tool_calc'),
                  icon: Icons.calculate_outlined,
                  onTap: () =>
                      _insertSnippet(context.tRead('builder_ui.snippet_calc')),
                  color: c.primary,
                ),
                _ToolBtn(
                  label: context.t('builder_ui.tool_note'),
                  icon: Icons.format_quote_rounded,
                  onTap: () =>
                      _insertSnippet(context.tRead('builder_ui.snippet_note')),
                  color: c.success,
                ),
                _ToolBtn(
                  label: context.t('builder_ui.tool_qa'),
                  icon: Icons.quiz_outlined,
                  onTap: () =>
                      _insertSnippet(context.tRead('builder_ui.snippet_qa')),
                  color: c.info,
                ),
                _ToolBtn(
                  label: context.t('builder_ui.tool_code'),
                  icon: Icons.code_rounded,
                  onTap: () =>
                      _insertSnippet(context.tRead('builder_ui.snippet_code')),
                  color: c.info,
                ),
                _ToolBtn(
                  label: context.t('builder_ui.tool_list'),
                  icon: Icons.format_list_bulleted_rounded,
                  onTap: () =>
                      _insertSnippet(context.tRead('builder_ui.snippet_list')),
                  color: c.textSecondary,
                ),
              ],
            ),
          ),
        ),

        _RevealsEditor(
          reveals: _reveals,
          headerLabel: revealHeader,
          onChanged: () => setState(() {}),
        ),

        // Body text editor
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 8,
              bottom: (widget.isDialog ? 0 : mq.viewInsets.bottom) + 14,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: c.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: TextField(
                controller: _bodyCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.65,
                  color: c.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: bodyHint,
                  hintStyle: TextStyle(color: c.textSecondary),
                  contentPadding: const EdgeInsets.all(14),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.isDialog) return inner;

    return Container(
      height: mq.size.height * 0.86,
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: inner,
    );
  }
}

class _ToolBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  const _ToolBtn({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Éditeur des blocs « Le savais-tu ? » / « Astuce examen »
// ─────────────────────────────────────────────────────────────────────────────
class _RevealsEditor extends StatelessWidget {
  final List<RevealBlock> reveals;
  final String headerLabel;
  final VoidCallback onChanged;

  const _RevealsEditor({
    required this.reveals,
    required this.headerLabel,
    required this.onChanged,
  });

  Future<void> _addReveal(BuildContext context) async {
    final result = await _showRevealDialog(context, initial: null);
    if (result != null) {
      reveals.add(result);
      onChanged();
    }
  }

  Future<void> _editReveal(BuildContext context, int idx) async {
    final result = await _showRevealDialog(context, initial: reveals[idx]);
    if (result != null) {
      reveals[idx] = result;
      onChanged();
    }
  }

  static Future<RevealBlock?> _showRevealDialog(
    BuildContext context, {
    RevealBlock? initial,
  }) async {
    final titleCtrl = TextEditingController(text: initial?.title ?? '');
    final contentCtrl = TextEditingController(text: initial?.content ?? '');
    return showDialog<RevealBlock>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return AlertDialog(
          backgroundColor: c.cardSurface,
          title: Text(
            initial == null
                ? ctx.t('builder_ui.reveal_add_title')
                : ctx.t('builder_ui.reveal_edit_title'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: ctx.t('builder_ui.reveal_question_label'),
                  hintText: ctx.t('builder_ui.reveal_question_hint'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: contentCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: ctx.t('builder_ui.reveal_content_label'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.t('common.cancel')),
            ),
            FilledButton(
              onPressed: () {
                final t = titleCtrl.text.trim();
                final body = contentCtrl.text.trim();
                if (t.isEmpty) return;
                Navigator.pop(ctx, RevealBlock(title: t, content: body));
              },
              child: Text(
                initial == null
                    ? ctx.t('builder_ui.reveal_add_btn')
                    : ctx.t('common.save'),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.05),
        border: Border(top: BorderSide(color: c.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.lightbulb_rounded, color: c.primary, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    headerLabel,
                    style: context.text.labelLarge?.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _addReveal(context),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(context.t('builder_ui.reveal_add_btn')),
                ),
              ],
            ),
          ),
          if (reveals.isNotEmpty)
            ...reveals.asMap().entries.map((entry) {
              final idx = entry.key;
              final r = entry.value;
              return Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: c.cardSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: c.warning,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: context.text.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          if (r.content.isNotEmpty)
                            Text(
                              r.content,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.edit_rounded, size: 15, color: c.primary),
                      onPressed: () => _editReveal(context, idx),
                    ),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 15,
                        color: c.error,
                      ),
                      onPressed: () {
                        reveals.removeAt(idx);
                        onChanged();
                      },
                    ),
                  ],
                ),
              );
            }),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
