import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/models/social_post.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/course_share_service.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../course_builder/course_studio_page.dart';
import '../course_builder/shared_courses_inbox_page.dart';
import '../social/post_composer_page.dart';

class EnseignantDashboardPage extends StatefulWidget {
  final bool embedded;

  const EnseignantDashboardPage({
    super.key,
    this.embedded = false,
  });

  @override
  State<EnseignantDashboardPage> createState() => _EnseignantDashboardPageState();
}

class _EnseignantDashboardPageState extends State<EnseignantDashboardPage> {
  List<TeacherCourseItem> _myCourses = [];
  bool _isLoading = true;
  String _teacherName = '';
  int _pendingSharedCount = 0;

  @override
  void initState() {
    super.initState();
    TeacherCoursesService.teacherCoursesVersion.addListener(
      _onTeacherCoursesChanged,
    );
    _loadTeacherData();
  }

  @override
  void dispose() {
    TeacherCoursesService.teacherCoursesVersion.removeListener(
      _onTeacherCoursesChanged,
    );
    super.dispose();
  }

  void _onTeacherCoursesChanged() {
    if (mounted) {
      _loadTeacherData();
    }
  }

  Future<void> _loadTeacherData() async {
    setState(() => _isLoading = true);
    final name = await AuthService.getUsername();
    final courses = await TeacherCoursesService.fetchMyCourses();
    final pendingShared = await CourseShareService.fetchPendingReceivedCount();
    if (mounted) {
      setState(() {
        _teacherName = name;
        _myCourses = courses;
        _pendingSharedCount = pendingShared;
        _isLoading = false;
      });
    }
  }

  Future<void> _togglePublish(TeacherCourseItem course) async {
    if (course.isPendingSubjectApproval) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tRead('subject_req.pending_publish_blocked')),
        ),
      );
      return;
    }
    final newStatus = !course.isPublished;
    await TeacherCoursesService.togglePublishStatus(course.id, course.isPublished);
    if (mounted) {
      setState(() {
        final index = _myCourses.indexWhere((c) => c.id == course.id);
        if (index != -1) {
          final updated = TeacherCourseItem(
            id: course.id,
            teacherId: course.teacherId,
            teacherName: course.teacherName,
            matiereId: course.matiereId,
            titre: course.titre,
            description: course.description,
            schoolLevel: course.schoolLevel,
            classe: course.classe,
            coverImageUrl: course.coverImageUrl,
            matiereNom: course.matiereNom,
            subjectId: course.subjectId,
            pendingSubjectRequestId: course.pendingSubjectRequestId,
            icone: course.icone,
            couleur: course.couleur,
            durationMinutes: course.durationMinutes,
            language: course.language,
            jsonData: course.jsonData,
            isPublished: newStatus,
            downloadsCount: course.downloadsCount,
            createdAt: course.createdAt,
          );
          _myCourses[index] = updated;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus
                ? context.tRead('teacher_ui.published_toast')
                : context.tRead('teacher_ui.unpublished_toast'),
          ),
        ),
      );
    }
  }

  Future<void> _deleteCourse(TeacherCourseItem course) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('teacher_ui.delete_course_title')),
        content: Text(
          AppL10n.tr(
            'teacher_ui.delete_course_body',
            {'title': course.titre},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppL10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: context.colors.error),
            child: Text(AppL10n.tr('common.delete')),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await TeacherCoursesService.deleteCourse(course.id);
      _loadTeacherData();
    }
  }

  Future<void> _renameCourse(TeacherCourseItem course) async {
    final titreCtrl = TextEditingController(text: course.titre);
    final descCtrl = TextEditingController(text: course.description);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('teacher_ui.rename_course')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titreCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppL10n.tr('teacher_ui.title_label'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: AppL10n.tr('teacher_ui.description_label'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppL10n.tr('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppL10n.tr('common.save')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final newTitre = titreCtrl.text.trim();
      final newDesc = descCtrl.text.trim();
      if (newTitre.isEmpty) return;
      await TeacherCoursesService.renameCourse(
        courseId: course.id,
        titre: newTitre,
        description: newDesc,
      );
      _loadTeacherData();
    }
  }

  void _openStudioForCourse(TeacherCourseItem course) {
    final provider = context.read<CustomCoursesProvider>();
    final isLoaded = provider.isCustomMatiere(course.matiereId);
    if (!isLoaded && course.jsonData.isNotEmpty) {
      try {
        final pkg = CustomCoursePackage.fromJson(course.jsonData);
        provider.saveEditedPackage(pkg);
      } catch (_) {}
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CourseStudioPage(
          matiereId: course.matiereId,
          teacherCourseId: course.id,
        ),
        fullscreenDialog: true,
      ),
    ).then((_) => _loadTeacherData());
  }

  void _showCourseActionsSheet(TeacherCourseItem course) {
    final couleur = CustomCoursePackage.colorFromHex(course.couleur);
    final icone = CustomCoursePackage.iconFromKey(course.icone);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final sc = ctx.colors;
        return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: sc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icone, color: couleur, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        course.titre,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: sc.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sc.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.edit_note_rounded, color: sc.primary),
                ),
                title: Text(
                  AppL10n.tr('teacher_ui.edit_in_studio'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(AppL10n.tr('teacher_ui.edit_in_studio_sub')),
                onTap: () {
                  Navigator.pop(ctx);
                  _openStudioForCourse(course);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sc.info.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.drive_file_rename_outline, color: sc.info),
                ),
                title: Text(
                  AppL10n.tr('teacher_ui.rename_course'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _renameCourse(course);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sc.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.visibility_outlined, color: sc.success),
                ),
                title: Text(
                  AppL10n.tr('teacher_ui.test_course'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/cours/${course.matiereId}');
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sc.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.delete_outline_rounded, color: sc.error),
                ),
                title: Text(
                  AppL10n.tr('teacher_ui.delete_course'),
                  style: TextStyle(fontWeight: FontWeight.w600, color: sc.error),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteCourse(course);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;
    final primary = c.primary;

    final totalDownloads =
        _myCourses.fold<int>(0, (sum, c) => sum + c.downloadsCount);

    final body = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            color: primary,
            onRefresh: _loadTeacherData,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final isWide = w >= 860;
                final gridCols = w >= 1220 ? 3 : (w >= 860 ? 2 : 1);

                final welcomeCard = Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [primary, primary.withValues(alpha: 0.8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person_pin_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.t('teacher_ui.greeting', {
                                    'name': _teacherName.isNotEmpty
                                        ? _teacherName
                                        : context.t('teacher_ui.default_name'),
                                  }),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  context.t('teacher_ui.greeting_sub'),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: _statPill(
                              label: context.t('teacher_ui.courses_created'),
                              value: '${_myCourses.length}',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _statPill(
                              label: context.t('teacher_ui.downloads'),
                              value: '$totalDownloads',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

                final createBtn = _actionButton(
                  label: context.t('teacher_ui.create_course'),
                  icon: Icons.add_circle_outline_rounded,
                  color: c.primary,
                  isDark: isDark,
                  onTap: () => context
                      .push('/course-builder')
                      .then((_) => _loadTeacherData()),
                );
                final catalogBtn = _actionButton(
                  label: context.t('teacher_ui.view_catalog'),
                  icon: Icons.public_rounded,
                  color: c.info,
                  isDark: isDark,
                  onTap: () => context.push('/catalogue'),
                );
                final inboxBtn = _actionButton(
                  label: _pendingSharedCount > 0
                      ? '${context.t('share_course.teacher_inbox_btn')} ($_pendingSharedCount)'
                      : context.t('share_course.teacher_inbox_btn'),
                  icon: Icons.move_to_inbox_rounded,
                  color: primary,
                  isDark: isDark,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SharedCoursesInboxPage(),
                    ),
                  ).then((_) => _loadTeacherData()),
                );

                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isWide ? 1160 : AppBreakpoints.feedMaxWidth,
                    ),
                    child: ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: isWide ? AppSpacing.lg : AppSpacing.md,
                        vertical: AppSpacing.md,
                      ),
                      children: [
                        if (isWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: welcomeCard),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  children: [
                                    createBtn,
                                    const SizedBox(height: 10),
                                    catalogBtn,
                                    const SizedBox(height: 10),
                                    inboxBtn,
                                  ],
                                ),
                              ),
                            ],
                          )
                        else ...[
                          welcomeCard,
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(child: createBtn),
                              const SizedBox(width: 12),
                              Expanded(child: catalogBtn),
                            ],
                          ),
                          const SizedBox(height: 12),
                          inboxBtn,
                        ],
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              context.t('teacher_ui.my_created_courses'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              context.t('teacher_ui.courses_count', {
                                'count': '${_myCourses.length}',
                              }),
                              style: TextStyle(
                                fontSize: 13,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_myCourses.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.menu_book_rounded,
                                    size: 56,
                                    color: c.textSecondary.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    context.t('teacher_ui.empty_title'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    context.t('teacher_ui.empty_sub'),
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () => context
                                        .push('/course-builder')
                                        .then((_) => _loadTeacherData()),
                                    icon: const Icon(Icons.add),
                                    label: Text(
                                      context.t('teacher_ui.create_first_course'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (gridCols == 1)
                          ..._myCourses.map(
                            (course) => _buildCourseItemCard(
                              course: course,
                              isDark: isDark,
                              primary: primary,
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (var i = 0; i < _myCourses.length; i += gridCols)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var j = 0; j < gridCols; j++) ...[
                                      if (j > 0) const SizedBox(width: 14),
                                      Expanded(
                                        child: i + j < _myCourses.length
                                            ? _buildCourseItemCard(
                                                course: _myCourses[i + j],
                                                isDark: isDark,
                                                primary: primary,
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ],
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('teacher_ui.space_title'),
          style: context.text.titleLarge,
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: context.t('common.refresh'),
            onPressed: _loadTeacherData,
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _statPill({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: c.cardSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseItemCard({
    required TeacherCourseItem course,
    required bool isDark,
    required Color primary,
  }) {
    final c = context.colors;
    final couleur = CustomCoursePackage.colorFromHex(course.couleur);
    final icone = CustomCoursePackage.iconFromKey(course.icone);

    return GestureDetector(
      onLongPress: () => _showCourseActionsSheet(course),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: couleur.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: course.coverImageUrl != null && course.coverImageUrl!.isNotEmpty
                    ? (course.coverImageUrl!.startsWith('data:image')
                        ? Image.memory(
                            base64Decode(course.coverImageUrl!.split(',').last),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(icone, color: couleur, size: 24),
                          )
                        : Image.network(
                            course.coverImageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(icone, color: couleur, size: 24),
                          ))
                    : Icon(icone, color: couleur, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.titre,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t(
                        'teacher_ui.downloads_meta',
                        {
                          'level': _localizedSchoolLevel(context, course.schoolLevel).toUpperCase(),
                          'classe': course.classe != null && course.classe!.trim().isNotEmpty
                              ? ' • ${course.classe!.trim()}'
                              : '',
                          'count': '${course.downloadsCount}',
                        },
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.t('teacher_ui.more_actions'),
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: c.textSecondary,
                ),
                onPressed: () => _showCourseActionsSheet(course),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              // Switch Publié / Brouillon (ou badge attente validation matière)
              if (course.isPendingSubjectApproval)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: c.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        size: 14,
                        color: c.warning,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.t('subject_req.pending_course_badge'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.warning,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: course.isPublished,
                      activeThumbColor: c.success,
                      onChanged: (_) => _togglePublish(course),
                    ),
                    Text(
                      course.isPublished
                          ? context.t('teacher_ui.status_online')
                          : context.t('teacher_ui.status_draft'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: course.isPublished
                            ? c.success
                            : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  // Bouton Modifier (Studio)
                  FilledButton.tonalIcon(
                    onPressed: () => _openStudioForCourse(course),
                    icon: const Icon(Icons.edit_note_rounded, size: 16),
                    label: Text(context.t('teacher_ui.edit_btn')),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                  ),
                  if (course.isPublished)
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PostComposerPage(
                            initialType: PostType.discovery,
                            initialTitle: context.tRead(
                              'teacher_ui.announce_title',
                              {'title': course.titre},
                            ),
                            initialBody: course.description.isNotEmpty
                                ? course.description
                                : context.tRead(
                                    'teacher_ui.announce_body_fallback',
                                    {'title': course.titre},
                                  ),
                            linkedCourseId: course.id,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.campaign_outlined, size: 16),
                      label: Text(context.t('teacher_ui.announce_btn')),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  // Bouton Tester
                  TextButton.icon(
                    onPressed: () => context.push('/cours/${course.matiereId}'),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: Text(context.t('teacher_ui.test_btn')),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
  }
}

String _localizedSchoolLevel(BuildContext context, String level) {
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
