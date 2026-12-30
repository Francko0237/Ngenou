import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/models/exercice.dart';
import '../../core/models/lecon.dart';
import '../../core/models/notion.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../modules/modules_registry.dart';

/// Lecteur de cours en lecture seule pour l'espace Parent.
/// Supporte aussi bien un `CustomCoursePackage` (cours privé de l'enfant ou cours
/// public enseignant) qu'un cours intégré (`ModulesRegistry`).
class ParentCourseReaderPage extends StatelessWidget {
  final String title;
  final String? description;
  final bool isPrivate;
  final String? teacherName;
  final CustomCoursePackage? customPackage;
  final String? builtinMatiereId;
  final Map<String, String> childNotionStatuses;

  const ParentCourseReaderPage({
    super.key,
    required this.title,
    this.description,
    required this.isPrivate,
    this.teacherName,
    this.customPackage,
    this.builtinMatiereId,
    this.childNotionStatuses = const {},
  });

  List<Notion> _resolveNotions() {
    if (customPackage != null) return customPackage!.notions;
    if (builtinMatiereId != null) {
      return ModulesRegistry.getNotions(builtinMatiereId!);
    }
    return const [];
  }

  List<Lecon> _resolveLecons(String notionId) {
    if (customPackage != null) {
      return customPackage!.lecons
          .where((l) => l.notionId == notionId)
          .toList();
    }
    if (builtinMatiereId != null) {
      return ModulesRegistry.getLeconsByNotion(builtinMatiereId!, notionId);
    }
    return const [];
  }

  List<Exercice> _resolveExercices(String notionId) {
    if (customPackage != null) {
      return customPackage!.exercices
          .where((e) => e.notionId == notionId)
          .toList();
    }
    if (builtinMatiereId != null) {
      return ModulesRegistry.getExercicesByNotion(builtinMatiereId!, notionId);
    }
    return const [];
  }

  Color _statusColor(AppColorTokens c, String status) {
    switch (status) {
      case 'maitrise':
      case 'termine':
      case 'completed':
        return c.success;
      case 'en_cours':
      case 'in_progress':
        return c.warning;
      default:
        return c.textSecondary;
    }
  }

  String _statusLabel(BuildContext context, String status) {
    switch (status) {
      case 'maitrise':
      case 'termine':
      case 'completed':
        return context.t('parent.status_done');
      case 'en_cours':
      case 'in_progress':
        return context.t('parent.status_in_progress');
      default:
        return context.t('parent.status_todo');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final notions = _resolveNotions();

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          title,
          style: context.text.titleLarge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _PillBadge(
                      label: isPrivate
                          ? context.t('parent.badge_private')
                          : context.t('parent.badge_public'),
                      color: isPrivate ? c.warning : c.info,
                      icon: isPrivate
                          ? Icons.lock_outline_rounded
                          : Icons.public_rounded,
                    ),
                    _PillBadge(
                      label: context.t('parent.readonly_badge'),
                      color: c.primary,
                      icon: Icons.visibility_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  title,
                  style: context.text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (teacherName != null && teacherName!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    context.t('parent.by_author', {'name': teacherName!}),
                    style: context.text.bodySmall?.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (description != null && description!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    description!,
                    style: context.text.bodyMedium?.copyWith(
                      color: c.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            context.t('parent.course_chapters', {'count': '${notions.length}'}),
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (notions.isEmpty)
            AppEmptyState(
              icon: Icons.menu_book_outlined,
              title: context.t('parent.no_chapters_title'),
              subtitle: context.t('parent.no_chapters_sub'),
            )
          else
            ...notions.asMap().entries.map((entry) {
              final idx = entry.key;
              final notion = entry.value;
              final status = childNotionStatuses[notion.id] ?? '';
              final lecons = _resolveLecons(notion.id);
              final exercices = _resolveExercices(notion.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _ParentLessonReaderPage(
                          courseTitle: title,
                          notionTitle: notion.titre,
                          lecons: lecons,
                          exercices: exercices,
                        ),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${idx + 1}',
                          style: context.text.labelLarge?.copyWith(
                            color: c.primary,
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
                              notion.titre,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${lecons.length} ${context.t('parent.lessons_short')} • ${exercices.length} ${context.t('parent.exercises_short')}',
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            if (status.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _PillBadge(
                                label: _statusLabel(context, status),
                                color: _statusColor(c, status),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: c.textSecondary,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ParentLessonReaderPage extends StatelessWidget {
  final String courseTitle;
  final String notionTitle;
  final List<Lecon> lecons;
  final List<Exercice> exercices;

  const _ParentLessonReaderPage({
    required this.courseTitle,
    required this.notionTitle,
    required this.lecons,
    required this.exercices,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              notionTitle,
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              courseTitle,
              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          if (lecons.isEmpty)
            AppEmptyState(
              icon: Icons.article_outlined,
              title: context.t('parent.no_lessons_title'),
              subtitle: context.t('parent.no_lessons_sub'),
            )
          else
            ...lecons.map(
              (lecon) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lecon.titre,
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        lecon.contenu,
                        style: context.text.bodyMedium?.copyWith(height: 1.55),
                      ),
                      if (lecon.explicationDetaillee != null &&
                          lecon.explicationDetaillee!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.subtleSurface,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: c.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('parent.detailed_explanation'),
                                style: context.text.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: c.info,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                lecon.explicationDetaillee!,
                                style: context.text.bodySmall?.copyWith(
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (exercices.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              context.t('parent.exercises_preview', {'count': '${exercices.length}'}),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...exercices.asMap().entries.map((entry) {
              final i = entry.key;
              final ex = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.t('parent.exercise_num')} ${i + 1}',
                        style: context.text.labelSmall?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ex.question,
                        style: context.text.bodyMedium?.copyWith(height: 1.45),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _PillBadge({
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
