import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/study_task.dart';
import '../../../core/models/task_priority.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../modules/modules_registry.dart';

Future<DateTime?> showAddTaskSheet(
  BuildContext context, {
  StudyTask? existing,
  DateTime? initialDate,
}) async {
  return showAppModalBottomSheet<DateTime?>(
    context: context,
    builder: (ctx) =>
        _AddTaskSheet(existing: existing, initialDate: initialDate),
  );
}

class _AddTaskSheet extends StatefulWidget {
  final StudyTask? existing;
  final DateTime? initialDate;

  const _AddTaskSheet({this.existing, this.initialDate});

  @override
  State<_AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<_AddTaskSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late DateTime _scheduledAt;
  late int _duration;
  late TaskPriority _priority;
  String? _matiereId;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleCtrl = TextEditingController(text: existing?.displayTitle ?? '');
    _scheduledAt =
        existing?.scheduledAt ??
        widget.initialDate ??
        DateTime.now().add(const Duration(hours: 1));
    _duration = existing?.durationMinutes ?? 30;
    _priority = existing?.priority ?? TaskPriority.normal;
    _matiereId =
        existing?.matiereId != null &&
            existing!.matiereId != 'manual' &&
            existing.matiereId != StudyTask.lifeRhythmMatiereId
        ? existing.matiereId
        : null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null) return;
    setState(() {
      _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_saving) return;
    setState(() => _saving = true);

    final scheduledAt = _scheduledAt;
    final title = _titleCtrl.text.trim();
    final provider = context.read<ScheduleProvider>();
    final matiere = _matiereId != null
        ? ModulesRegistry.getMatiere(_matiereId!)
        : null;

    if (mounted) Navigator.pop(context, scheduledAt);

    if (widget.existing != null) {
      await provider.updateTaskDetails(
        taskId: widget.existing!.id,
        title: title,
        scheduledAt: scheduledAt,
        durationMinutes: _duration,
        priority: _priority,
        matiereId: matiere?.id,
        matiereNom: matiere?.nom ?? _matiereId,
      );
    } else {
      await provider.addManualTask(
        title: title,
        scheduledAt: scheduledAt,
        durationMinutes: _duration,
        priority: _priority,
        matiereId: matiere?.id,
        matiereNom: matiere?.nom ?? _matiereId,
      );
    }
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _formatTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isNew = widget.existing == null;
    final hPad = context.screenWidth < 360 ? 12.0 : AppSpacing.cardPadding;

    final matieres = ModulesRegistry.matieres;
    return AppBottomSheet(
      title: isNew ? context.t('tasks.new_task') : context.t('tasks.edit_task'),
      heightFactor: context.isDesktop ? null : 0.9,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            hPad,
            AppSpacing.md,
            hPad,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Champ : Titre ──
              AppTextFormField(
                controller: _titleCtrl,
                textInputAction: TextInputAction.done,
                autofocus: isNew,
                hintText: context.t('tasks.title_hint'),
                prefixIcon: Icons.drive_file_rename_outline_rounded,
                style: context.text.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return context.tRead('tasks.title_required');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // ── Section : Date & heure ──
              _SectionLabel(label: context.t('tasks.section_when')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _PickerButton(
                      icon: Icons.calendar_today_rounded,
                      label: _formatDate(_scheduledAt),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickerButton(
                      icon: Icons.access_time_rounded,
                      label: _formatTime(_scheduledAt),
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Section : Durée ──
              _SectionLabel(label: context.t('tasks.section_duration')),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.timelapse_rounded,
                              size: 16,
                              color: c.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.t('tasks.estimated_duration'),
                              style: context.text.bodyMedium?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            '$_duration min',
                            style: context.text.labelSmall?.copyWith(
                              fontSize: 12,
                              color: c.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _duration.toDouble(),
                      min: 15,
                      max: 180,
                      divisions: 11,
                      activeColor: c.primary,
                      inactiveColor: c.primary.withValues(alpha: 0.15),
                      label: '$_duration min',
                      onChanged: (v) => setState(() => _duration = v.round()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Section : Priorité ──
              _SectionLabel(label: context.t('tasks.section_priority')),
              const SizedBox(height: 8),
              Row(
                children: TaskPriority.values.map((p) {
                  final selected = _priority == p;
                  final isUrgent = p == TaskPriority.urgent;
                  final chipColor = isUrgent ? c.error : c.success;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: p != TaskPriority.values.last ? 10 : 0,
                      ),
                      child: GestureDetector(
                        onTap: () => setState(() => _priority = p),
                        child: AnimatedContainer(
                          duration: AppDurations.normal,
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? chipColor.withValues(alpha: 0.12)
                                : c.subtleSurface,
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                            border: Border.all(
                              color: selected
                                  ? chipColor.withValues(alpha: 0.5)
                                  : c.border,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isUrgent
                                    ? Icons.priority_high_rounded
                                    : Icons.check_circle_outline_rounded,
                                size: 16,
                                color: selected ? chipColor : c.textDisabled,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                p.label,
                                style: context.text.bodyMedium?.copyWith(
                                  fontSize: 13,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected ? chipColor : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // ── Section : Matière ──
              _SectionLabel(label: context.t('tasks.section_subject')),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  border: Border.all(color: c.border),
                ),
                child: DropdownButtonFormField<String?>(
                  initialValue: _matiereId,
                  isExpanded: true,
                  dropdownColor: c.cardSurface,
                  icon: Icon(Icons.expand_more_rounded, color: c.textSecondary),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    prefixIcon: Icon(
                      Icons.menu_book_outlined,
                      color: c.primary,
                      size: 20,
                    ),
                  ),
                  style: context.text.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                  hint: Text(
                    context.t('tasks.no_subject'),
                    style: context.text.bodyMedium?.copyWith(
                      color: c.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.t('tasks.none'))),
                    ...matieres.map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(m.nom, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _matiereId = v),
                ),
              ),
              const SizedBox(height: 28),

              // ── Bouton de sauvegarde ──
              AppButton(
                label: isNew ? context.t('tasks.add_task') : context.t('common.save'),
                icon: isNew ? Icons.add_rounded : Icons.save_rounded,
                loading: _saving,
                fullWidth: true,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Widgets utilitaires ───────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: context.text.labelSmall?.copyWith(letterSpacing: 0.8),
    );
  }
}

class _PickerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PickerButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: c.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(AppRadius.input),
          border: Border.all(color: c.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: c.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
