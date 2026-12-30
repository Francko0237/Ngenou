import 'dart:convert';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/services/parent_monitoring_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/user_avatar.dart';
import '../../modules/modules_registry.dart';
import '../accueil/widgets/app_bottom_nav.dart';
import 'parent_course_reader_page.dart';

/// Vue détaillée d'un enfant suivi par un parent :
/// - Barre de navigation inférieure sur mobile (Progression, Cours, Abonnements, Groupes)
/// - Rail latéral propre sur desktop
/// - Bouton retour explicite vers « Mes Enfants »
/// - Lecture seule des cours privés et publics de l'enfant
class ParentChildDetailPage extends StatefulWidget {
  final String studentId;
  final String? initialName;
  final String? initialAvatarUrl;
  final String? initialGrade;
  final String? initialLevel;

  const ParentChildDetailPage({
    super.key,
    required this.studentId,
    this.initialName,
    this.initialAvatarUrl,
    this.initialGrade,
    this.initialLevel,
  });

  @override
  State<ParentChildDetailPage> createState() => _ParentChildDetailPageState();
}

class _ParentChildDetailPageState extends State<ParentChildDetailPage> {
  int _tabIndex = 0; // 0=Progression, 1=Cours, 2=Abonnements, 3=Groupes
  bool _loading = true;
  Object? _error;
  ChildMonitoringDetail? _detail;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await ParentMonitoringService.getChildDetail(
        widget.studentId,
      );
      if (mounted) {
        setState(() {
          _detail = data;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  CustomCoursePackage? _tryParsePackage(dynamic raw) {
    try {
      if (raw == null) return null;
      final map = raw is String
          ? jsonDecode(raw) as Map<String, dynamic>
          : Map<String, dynamic>.from(raw as Map);
      return CustomCoursePackage.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _notionStatusesFor(String matiereId) {
    final map = <String, String>{};
    for (final row in _detail?.notions ?? const <Map<String, dynamic>>[]) {
      if (row['matiere_id']?.toString() == matiereId) {
        final nId = row['notion_id']?.toString();
        final st = row['statut']?.toString();
        if (nId != null && st != null) map[nId] = st;
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDesktop = context.isDesktop;
    final isEn = Localizations.localeOf(context).languageCode == 'en';

    final profile = _detail?.profile;
    final name = profile?['username']?.toString() ?? widget.initialName ?? 'Élève';
    final avatarUrl = profile?['avatar_url']?.toString() ?? widget.initialAvatarUrl;
    final grade = profile?['school_grade']?.toString() ?? widget.initialGrade;
    final level = profile?['school_level']?.toString() ?? widget.initialLevel;
    final gradeLabel = SchoolGrades.label(grade, fallbackLevel: level, english: isEn);

    final navItems = [
      AppBottomNavItem(
        label: context.t('parent.tab_progression'),
        icon: Icons.insights_outlined,
        activeIcon: Icons.insights_rounded,
      ),
      AppBottomNavItem(
        label: context.t('parent.tab_courses'),
        icon: Icons.auto_stories_outlined,
        activeIcon: Icons.auto_stories_rounded,
      ),
      AppBottomNavItem(
        label: context.t('parent.tab_following'),
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
      ),
      AppBottomNavItem(
        label: context.t('parent.tab_groups'),
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
      ),
    ];

    Widget content;
    if (_loading) {
      content = const Center(child: CircularProgressIndicator());
    } else if (_error != null || _detail == null) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppEmptyState(
            icon: Icons.error_outline_rounded,
            title: context.t('parent.load_error_title'),
            subtitle: _error?.toString() ?? '',
            actionLabel: context.t('common.retry'),
            onAction: _loadDetail,
          ),
        ),
      );
    } else {
      content = IndexedStack(
        index: _tabIndex,
        children: [
          _buildProgressionTab(context, _detail!),
          _buildCoursesTab(context, _detail!),
          _buildFollowingTab(context, _detail!),
          _buildGroupsTab(context, _detail!),
        ],
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        leading: IconButton(
          tooltip: context.t('common.back'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Row(
          children: [
            UserAvatar(name: name, avatarUrl: avatarUrl, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: context.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    gradeLabel,
                    style: context.text.labelSmall?.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.t('common.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadDetail,
          ),
        ],
      ),
      body: isDesktop
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (idx) =>
                      setState(() => _tabIndex = idx),
                  backgroundColor: c.cardSurface,
                  labelType: NavigationRailLabelType.all,
                  destinations: navItems
                      .map(
                        (item) => NavigationRailDestination(
                          icon: Icon(item.icon),
                          selectedIcon: Icon(item.activeIcon),
                          label: Text(item.label),
                        ),
                      )
                      .toList(),
                ),
                VerticalDivider(width: 1, color: c.divider),
                Expanded(child: content),
              ],
            )
          : content,
      bottomNavigationBar: isDesktop
          ? null
          : AppBottomNav(
              selectedIndex: _tabIndex,
              onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
              items: navItems,
            ),
    );
  }

  // ─── ONGLET 0 : PROGRESSION ─────────────────────────────────────────────────
  Widget _buildProgressionTab(
    BuildContext context,
    ChildMonitoringDetail detail,
  ) {
    final c = context.colors;
    final notions = detail.notions;
    final scores = detail.scores;
    final dailies = detail.dailySessions;
    final tasks = detail.tasks;
    final badges = detail.badges;

    final completedNotions = notions.where((n) {
      final st = n['statut']?.toString() ?? '';
      return st == 'maitrise' || st == 'termine' || st == 'completed';
    }).length;

    final avgScore = scores.isEmpty
        ? 0.0
        : scores
                .map((s) => (s['pourcentage'] as num?)?.toDouble() ?? 0.0)
                .reduce((a, b) => a + b) /
            scores.length;

    final completedDailies =
        dailies.where((d) => d['completed'] == true).length;
    final completedTasks = tasks.where((t) {
      final st = t['status']?.toString() ?? '';
      return st == 'done' || st == 'completed';
    }).length;

    // Groupement par matière
    final bySubject = <String, List<Map<String, dynamic>>>{};
    for (final n in notions) {
      final mId = n['matiere_id']?.toString() ?? 'other';
      bySubject.putIfAbsent(mId, () => []).add(n);
    }

    return RefreshIndicator(
      onRefresh: _loadDetail,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Privacy banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.info.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: c.info.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: c.info),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('parent.privacy_banner'),
                    style: context.text.bodySmall?.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // KPI grid
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _KpiTile(
                icon: Icons.grade_rounded,
                color: c.primary,
                value: '${avgScore.toStringAsFixed(0)}%',
                label: context.t('parent.kpi_avg_score'),
              ),
              _KpiTile(
                icon: Icons.check_circle_rounded,
                color: c.success,
                value: '$completedNotions/${notions.length}',
                label: context.t('parent.kpi_notions'),
              ),
              _KpiTile(
                icon: Icons.local_fire_department_rounded,
                color: c.warning,
                value: '$completedDailies',
                label: context.t('parent.kpi_challenges'),
              ),
              _KpiTile(
                icon: Icons.task_alt_rounded,
                color: c.info,
                value: '$completedTasks/${tasks.length}',
                label: context.t('parent.kpi_tasks'),
              ),
              _KpiTile(
                icon: Icons.emoji_events_rounded,
                color: AppBrandPalette.aiAccent,
                value: '${badges.length}',
                label: context.t('parent.kpi_badges'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Progression par matière
          Text(
            context.t('parent.by_subject_title'),
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (bySubject.isEmpty)
            AppEmptyState(
              icon: Icons.insights_outlined,
              title: context.t('parent.no_progression_title'),
              subtitle: context.t('parent.no_progression_sub'),
            )
          else
            ...bySubject.entries.map((entry) {
              final mId = entry.key;
              final list = entry.value;
              final done = list.where((n) {
                final st = n['statut']?.toString() ?? '';
                return st == 'maitrise' || st == 'termine' || st == 'completed';
              }).length;
              final pct = list.isEmpty ? 0.0 : done / list.length;
              final builtin = ModulesRegistry.getMatiere(mId);
              final label = builtin?.nom ?? mId;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '$done/${list.length} (${(pct * 100).round()}%)',
                            style: context.text.labelSmall?.copyWith(
                              color: c.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 7,
                          backgroundColor: c.subtleSurface,
                          color: c.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

          // Derniers scores
          if (scores.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.t('parent.recent_scores_title'),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...scores.take(10).map((s) {
              final pct = (s['pourcentage'] as num?)?.toDouble() ?? 0.0;
              final color = pct >= 70
                  ? c.success
                  : pct >= 50
                  ? c.warning
                  : c.error;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${pct.round()}%',
                          style: context.text.labelMedium?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s['notion_id']?.toString() ?? '',
                              style: context.text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${s['score']}/${s['total']} • ${s['matiere_id']}',
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],

          // Défis quotidiens
          if (dailies.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.t('parent.daily_sessions_title'),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: dailies.take(14).map((d) {
                final done = d['completed'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: (done ? c.success : c.warning).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: (done ? c.success : c.warning)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        d['date']?.toString() ?? '',
                        style: context.text.labelSmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      Text(
                        '${d['score']}/${d['total']}',
                        style: context.text.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: done ? c.success : c.warning,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          // Tâches de révision
          if (tasks.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.t('parent.tasks_title'),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...tasks.take(12).map((t) {
              final st = t['status']?.toString() ?? '';
              final isDone = st == 'done' || st == 'completed';
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isDone
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: isDone ? c.success : c.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (t['title']?.toString().isNotEmpty == true)
                                  ? t['title'].toString()
                                  : (t['matiere_nom']?.toString() ?? ''),
                              style: context.text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                decoration:
                                    isDone ? TextDecoration.lineThrough : null,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${t['matiere_nom']} • ${t['duration_minutes']} min',
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],

          // Badges
          if (badges.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.t('parent.badges_title'),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: badges.map((b) {
                return AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.emoji_events_rounded, size: 18, color: c.warning),
                      const SizedBox(width: 6),
                      Text(
                        b['nom']?.toString() ?? '',
                        style: context.text.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ─── ONGLET 1 : COURS PRIVÉS & PUBLICS ──────────────────────────────────────
  Widget _buildCoursesTab(BuildContext context, ChildMonitoringDetail detail) {
    final c = context.colors;
    final privateList = detail.privateCourses;
    final publicList = detail.publicCourses;

    return RefreshIndicator(
      onRefresh: _loadDetail,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Cours privés
          Text(
            context.t('parent.private_courses_title', {
              'count': '${privateList.length}',
            }),
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (privateList.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                context.t('parent.no_private_courses'),
                style: context.text.bodySmall?.copyWith(color: c.textSecondary),
              ),
            )
          else
            ...privateList.map((row) {
              final pkg = _tryParsePackage(row['json_data']);
              final mId = row['matiere_id']?.toString() ?? '';
              final title = pkg?.matiere.nom ?? mId;
              final desc = pkg?.matiere.description ?? '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ParentCourseReaderPage(
                          title: title,
                          description: desc,
                          isPrivate: true,
                          customPackage: pkg,
                          childNotionStatuses: _notionStatusesFor(mId),
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.lock_outline_rounded, color: c.warning),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (desc.isNotEmpty)
                              Text(
                                desc,
                                style: context.text.bodySmall?.copyWith(
                                  color: c.textSecondary,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            const SizedBox(height: 4),
                            Text(
                              '${context.t('parent.badge_private')} • ${pkg?.notions.length ?? 0} ${context.t('parent.chapters_short')}',
                              style: context.text.labelSmall?.copyWith(
                                color: c.warning,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: AppSpacing.lg),

          // Cours publics (catalogue enseignant + modules intégrés)
          Text(
            context.t('parent.public_courses_title', {
              'count': '${publicList.length}',
            }),
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (publicList.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                context.t('parent.no_public_courses'),
                style: context.text.bodySmall?.copyWith(color: c.textSecondary),
              ),
            )
          else
            ...publicList.map((row) {
              final pkg = _tryParsePackage(row['json_data']);
              final mId = row['matiere_id']?.toString() ?? '';
              final title = row['titre']?.toString() ?? pkg?.matiere.nom ?? mId;
              final desc = row['description']?.toString() ?? '';
              final teacher = row['teacher_name']?.toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ParentCourseReaderPage(
                          title: title,
                          description: desc,
                          isPrivate: false,
                          teacherName: teacher,
                          customPackage: pkg,
                          childNotionStatuses: _notionStatusesFor(mId),
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.info.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.public_rounded, color: c.info),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (teacher != null && teacher.isNotEmpty)
                              Text(
                                context.t('parent.by_author', {'name': teacher}),
                                style: context.text.bodySmall?.copyWith(
                                  color: c.info,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (desc.isNotEmpty)
                              Text(
                                desc,
                                style: context.text.bodySmall?.copyWith(
                                  color: c.textSecondary,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // ─── ONGLET 2 : ABONNEMENTS (COMPTES SUIVIS) ────────────────────────────────
  Widget _buildFollowingTab(
    BuildContext context,
    ChildMonitoringDetail detail,
  ) {
    final c = context.colors;
    final list = detail.following;

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppEmptyState(
            icon: Icons.person_outline_rounded,
            title: context.t('parent.no_following_title'),
            subtitle: context.t('parent.no_following_sub'),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDetail,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final row = list[idx];
          final name = row['username']?.toString() ?? 'Membre';
          final avatar = row['avatar_url']?.toString();
          final role = row['role']?.toString() ?? 'student';
          final verified = row['is_verified'] == true;
          final bio = row['bio']?.toString() ?? '';

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  UserAvatar(name: name, avatarUrl: avatar, radius: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: context.text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (verified) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: c.info,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          role == 'teacher'
                              ? context.t('auth.role_teacher')
                              : role == 'admin'
                              ? context.t('settings.role_admin')
                              : context.t('auth.role_student'),
                          style: context.text.labelSmall?.copyWith(
                            color: c.primary,
                          ),
                        ),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            bio,
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── ONGLET 3 : GROUPES ─────────────────────────────────────────────────────
  Widget _buildGroupsTab(BuildContext context, ChildMonitoringDetail detail) {
    final c = context.colors;
    final list = detail.groups;

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppEmptyState(
            icon: Icons.groups_outlined,
            title: context.t('parent.no_groups_title'),
            subtitle: context.t('parent.no_groups_sub'),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDetail,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final g = list[idx];
          final name = g['name']?.toString() ?? 'Groupe';
          final desc = g['description']?.toString() ?? '';
          final cat = g['category']?.toString() ?? '';
          final visibility = g['visibility']?.toString() ?? 'public';
          final membersCount = (g['members_count'] as num?)?.toInt() ?? 0;

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.groups_rounded, color: c.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$membersCount ${context.t('parent.members_short')}'
                          '${cat.isNotEmpty ? ' • $cat' : ''}'
                          ' • ${visibility == 'private' ? context.t('parent.badge_private') : context.t('parent.badge_public')}',
                          style: context.text.labelSmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                        if (desc.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            desc,
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _KpiTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minWidth: 132),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            style: context.text.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
