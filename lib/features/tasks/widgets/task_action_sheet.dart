import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/study_task.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import 'add_task_sheet.dart';

Future<bool> showTaskActionSheet(BuildContext context, StudyTask task) async {
  final result = await showAppModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => _TaskActionSheet(task: task),
  );
  return result ?? false;
}

class _TaskActionSheet extends StatelessWidget {
  final StudyTask task;

  const _TaskActionSheet({required this.task});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<ScheduleProvider>();
    final c = context.colors;
    final canEdit = task.isPending;

    return AppBottomSheet(
      title: task.displayTitle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canEdit)
              _ActionTile(
                icon: Icons.edit_rounded,
                label: context.t('common.edit'),
                color: c.primary,
                onTap: () async {
                  Navigator.pop(context);
                  final newDate = await showAddTaskSheet(
                    context,
                    existing: task,
                  );
                  if (newDate != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.tRead('tasks.updated_snack'))),
                    );
                  }
                },
              ),
            if (canEdit)
              _ActionTile(
                icon: Icons.check_circle_rounded,
                label: context.t('tasks.mark_done'),
                color: c.success,
                onTap: () async {
                  await provider.completeTask(task.id);
                  if (context.mounted) Navigator.pop(context, true);
                },
              ),
            if (canEdit)
              _ActionTile(
                icon: Icons.cancel_outlined,
                label: context.t('tasks.cancel_task'),
                color: c.warning,
                onTap: () async {
                  await provider.cancelTask(task.id);
                  if (context.mounted) Navigator.pop(context, true);
                },
              ),
            if (task.isManual || canEdit)
              _ActionTile(
                icon: Icons.delete_outline_rounded,
                label: context.t('common.delete'),
                color: c.error,
                onTap: () async {
                  await provider.deleteTask(task.id);
                  if (context.mounted) Navigator.pop(context, true);
                },
              ),
            if (!canEdit && task.status == TaskStatus.completed)
              _ActionTile(
                icon: Icons.restore_rounded,
                label: context.t('tasks.restore_pending'),
                color: c.warning,
                onTap: () async {
                  await provider.updateTaskDetails(
                    taskId: task.id,
                    title: task.displayTitle,
                    scheduledAt: task.scheduledAt,
                    durationMinutes: task.durationMinutes,
                    priority: task.priority,
                  );
                  if (context.mounted) Navigator.pop(context, true);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        label,
        style: context.text.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        ),
      ),
      onTap: onTap,
    );
  }
}
