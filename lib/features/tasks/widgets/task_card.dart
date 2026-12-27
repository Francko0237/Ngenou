import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/study_task.dart';
import '../../../core/models/task_priority.dart';
import '../../../core/widgets/app_chip.dart';
import '../task_format.dart';

class TaskCard extends StatelessWidget {
  final StudyTask task;
  final VoidCallback? onTap;
  final ValueChanged<bool?>? onChecked;

  const TaskCard({
    super.key,
    required this.task,
    this.onTap,
    this.onChecked,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDone = task.status == TaskStatus.completed;
    final isCancelled = task.status == TaskStatus.cancelled;
    final accent = task.isLate && task.isPending
        ? c.error
        : taskAccentColor(task.matiereId, context);
    final bg = isDone || isCancelled ? c.subtleSurface : c.cardSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: c.border),
              boxShadow: isDark ? null : AppShadows.cardLight(),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 5,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(AppRadius.card),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (onChecked != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: SizedBox(
                                width: 28,
                                height: 28,
                                child: Checkbox(
                                  value: isDone,
                                  onChanged:
                                      isDone || isCancelled ? null : onChecked,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ),
                          if (onChecked != null) const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  task.displayTitle,
                                  style: context.text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    decoration: isDone || isCancelled
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: isDone || isCancelled
                                        ? c.textDisabled
                                        : c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 15,
                                          color: c.textSecondary,
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        Text(
                                          TaskFormat.time(task.scheduledAt),
                                          style: context.text.bodySmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ],
                                    ),
                                    _PriorityBadge(priority: task.priority),
                                    if (task.isLate && task.isPending)
                                      AppBadge(
                                        label: context.t('tasks.late_badge'),
                                        tone: AppSemanticTone.error,
                                      ),
                                    if (isDone)
                                      AppBadge(
                                        label: context.t('tasks.done_badge'),
                                        tone: AppSemanticTone.success,
                                      ),
                                    if (isCancelled)
                                      const _CancelledChip(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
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

class _PriorityBadge extends StatelessWidget {
  final TaskPriority priority;

  const _PriorityBadge({required this.priority});

  @override
  Widget build(BuildContext context) {
    final isUrgent = priority == TaskPriority.urgent;
    return AppBadge(
      label: priority.label,
      icon: isUrgent ? Icons.bolt_rounded : Icons.circle,
      tone: isUrgent ? AppSemanticTone.error : AppSemanticTone.primary,
    );
  }
}

class _CancelledChip extends StatelessWidget {
  const _CancelledChip();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.border),
      ),
      child: Text(
        context.t('tasks.cancelled_badge'),
        style: context.text.labelSmall?.copyWith(color: c.textSecondary),
      ),
    );
  }
}
