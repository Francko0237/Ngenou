import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../models/task_priority.dart';
import '../providers/schedule_provider.dart';
import '../services/ai_app_tools_registry.dart';
import '../services/chat_sound_service.dart';
import 'app_button.dart';

/// Carte interactive affichée sous une réponse IA lorsque Ngenou propose
/// d'ajouter 1 à 5 séances de révision dans l'emploi du temps.
class AiScheduleProposalCard extends StatefulWidget {
  final AiScheduleProposal proposal;

  const AiScheduleProposalCard({
    super.key,
    required this.proposal,
  });

  @override
  State<AiScheduleProposalCard> createState() => _AiScheduleProposalCardState();
}

class _AiScheduleProposalCardState extends State<AiScheduleProposalCard> {
  late List<AiProposedTask> _tasks;
  bool _saving = false;
  bool _added = false;

  @override
  void initState() {
    super.initState();
    _tasks = List<AiProposedTask>.from(widget.proposal.tasks);
  }

  @override
  void didUpdateWidget(covariant AiScheduleProposalCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.proposal.id != widget.proposal.id) {
      _tasks = List<AiProposedTask>.from(widget.proposal.tasks);
      _saving = false;
      _added = false;
    }
  }

  Future<void> _confirmAdd() async {
    if (_saving || _added || _tasks.isEmpty) return;
    setState(() => _saving = true);

    try {
      final scheduleProvider = context.read<ScheduleProvider>();
      for (final task in _tasks) {
        await scheduleProvider.addManualTask(
          title: task.title,
          scheduledAt: task.scheduledAt,
          durationMinutes: task.durationMinutes,
          priority: task.priority,
          matiereId: task.matiereId,
          matiereNom: task.matiereNom,
        );
      }
      if (!mounted) return;
      ChatSoundService.instance.playAdded();
      final count = _tasks.length;
      setState(() {
        _saving = false;
        _added = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tRead('ai_chat.proposal_added_snack', {'count': '$count'}),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatDateShort(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  String _formatTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_tasks.isEmpty) return const SizedBox.shrink();

    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final count = _tasks.length;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? c.elevatedSurface.withValues(alpha: 0.72)
            : c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: _added
              ? c.success.withValues(alpha: 0.45)
              : c.primary.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        boxShadow: isDark ? const [] : AppShadows.cardLight(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête de la proposition
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: (_added ? c.success : c.primary).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _added ? Icons.event_available_rounded : Icons.calendar_month_rounded,
                  size: 18,
                  color: _added ? c.success : c.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.proposal.planTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  context.t('ai_chat.proposal_session_count', {'count': '$count'}),
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Liste des séances proposées
          for (int i = 0; i < _tasks.length; i++) ...[
            _buildTaskRow(context, _tasks[i], i),
            if (i < _tasks.length - 1) const SizedBox(height: 7),
          ],

          const SizedBox(height: 12),

          // Bouton d'action ou confirmation verte
          if (_added)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.success.withValues(alpha: isDark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(
                  color: c.success.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, size: 17, color: c.success),
                  const SizedBox(width: 7),
                  Text(
                    context.t('ai_chat.proposal_added'),
                    style: context.text.labelLarge?.copyWith(
                      color: c.success,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            )
          else
            AppButton(
              label: count == 1
                  ? context.t('ai_chat.proposal_add_one')
                  : context.t('ai_chat.proposal_add_many', {'count': '$count'}),
              icon: Icons.add_task_rounded,
              loading: _saving,
              fullWidth: true,
              onPressed: _saving ? null : _confirmAdd,
            ),
        ],
      ),
    );
  }

  Widget _buildTaskRow(BuildContext context, AiProposedTask task, int index) {
    final c = context.colors;
    final isUrgent = task.priority == TaskPriority.urgent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.subtleSurface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: task.hasOverlapWarning
              ? c.warning.withValues(alpha: 0.45)
              : c.divider,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Créneau horaire compact
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatDateShort(task.scheduledAt),
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
                Text(
                  _formatTime(task.scheduledAt),
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${task.durationMinutes} min',
                      style: context.text.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: c.textSecondary,
                      ),
                    ),
                    if (task.matiereNom != null && task.matiereNom!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: c.cardSurface,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          task.matiereNom!,
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 9.5,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                    if (isUrgent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: c.error.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          context.t('ai_chat.proposal_priority_urgent'),
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: c.error,
                          ),
                        ),
                      ),
                    if (task.hasOverlapWarning)
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: c.warning,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!_added && _tasks.length > 1)
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: _saving
                  ? null
                  : () => setState(() => _tasks.removeAt(index)),
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: c.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
