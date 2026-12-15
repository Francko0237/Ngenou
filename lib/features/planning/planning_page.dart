import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/models/study_schedule.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_empty_state.dart';
import 'schedule_detail_page.dart';
import 'schedule_wizard_page.dart';

class PlanningPage extends StatefulWidget {
  const PlanningPage({super.key});

  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ScheduleProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final provider = context.watch<ScheduleProvider>();

    return Scaffold(
      backgroundColor: c.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = math.max(
            AppSpacing.md,
            (constraints.maxWidth - AppBreakpoints.feedMaxWidth) / 2,
          );
          return CustomScrollView(
            slivers: [
              _buildAppBar(context, provider, horizontalPadding),
              if (provider.isLoading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (provider.schedules.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppBreakpoints.feedMaxWidth,
                      ),
                      child: AppEmptyState(
                        icon: Icons.calendar_month_rounded,
                        title: 'Aucun emploi du temps',
                        subtitle:
                            'Créez un planning personnalisé avec l\'IA pour organiser vos révisions efficacement.',
                        actionLabel: 'Créer mon planning',
                        onAction: () => _openWizard(context),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    0,
                    horizontalPadding,
                    100,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final s = provider.schedules[index];
                      return _ScheduleCard(
                        schedule: s,
                        onTap: () => _openScheduleDetail(context, s),
                        onEdit: () => _openEditWizard(context, s),
                        onRegenerate: () => _regenerate(context, s.id),
                        onDelete: () => _delete(context, s.id),
                      );
                    }, childCount: provider.schedules.length),
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openWizard(context),
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        elevation: 3,
        icon: const Icon(Icons.add_rounded),
        label: Text(
          'Nouveau planning',
          style: context.text.labelLarge?.copyWith(color: c.onPrimary),
        ),
      ),
    );
  }

  Widget _buildAppBar(
    BuildContext context,
    ScheduleProvider provider,
    double horizontalPadding,
  ) {
    final c = context.colors;
    return SliverAppBar(
      expandedHeight: 130,
      floating: false,
      pinned: true,
      backgroundColor: c.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: EdgeInsets.only(left: horizontalPadding + 4, bottom: 16),
        title: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emploi du temps',
              style: context.text.headlineMedium?.copyWith(fontSize: 22),
            ),
            if (!provider.isLoading)
              Text(
                provider.schedules.isEmpty
                    ? 'Aucun planning'
                    : '${provider.schedules.length} planning${provider.schedules.length > 1 ? 's' : ''}',
                style: context.text.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  void _openWizard(BuildContext context) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const ScheduleWizardPage()),
    ).then((_) {
      if (context.mounted) context.read<ScheduleProvider>().load();
    });
  }

  void _openEditWizard(BuildContext context, StudySchedule schedule) {
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ScheduleWizardPage(scheduleToEdit: schedule),
      ),
    ).then((changed) {
      if (changed == true && context.mounted) {
        context.read<ScheduleProvider>().load();
      }
    });
  }

  void _openScheduleDetail(BuildContext context, StudySchedule schedule) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ScheduleDetailPage(schedule: schedule)),
    ).then((_) {
      if (context.mounted) context.read<ScheduleProvider>().load();
    });
  }

  Future<void> _regenerate(BuildContext context, String id) async {
    final c = context.colors;
    final schedule = context.read<ScheduleProvider>().schedules.firstWhere(
      (s) => s.id == id,
    );
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: Text('Régénérer ?', style: context.text.titleLarge),
        content: Text(
          'L\'IA va recréer un nouvel emploi du temps pour ${StudySchedule.dateRangeLabel(schedule.periodStart, schedule.periodEnd)}. '
          'Les tâches actuelles seront remplacées.',
          style: context.text.bodyMedium,
        ),
        actions: [
          AppButton(
            label: 'Annuler',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          AppButton(
            label: 'Régénérer',
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const _RegenerationLoadingDialog(),
      );
      try {
        await context.read<ScheduleProvider>().regenerateSchedule(id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Planning régénéré avec succès !'),
              backgroundColor: c.primary,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(formatUserError(e)),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
            ),
          );
        }
      } finally {
        if (context.mounted) Navigator.pop(context);
      }
    }
  }

  Future<void> _delete(BuildContext context, String id) async {
    final c = context.colors;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: Text('Supprimer ?', style: context.text.titleLarge),
        content: Text(
          'Cet emploi du temps et toutes ses tâches seront supprimés définitivement.',
          style: context.text.bodyMedium,
        ),
        actions: [
          AppButton(
            label: 'Annuler',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          AppButton(
            label: 'Supprimer',
            color: c.error,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      await context.read<ScheduleProvider>().deleteSchedule(id);
    }
  }
}

// ── Card planning ────────────────────────────────────────────────────────────

class _ScheduleCard extends StatelessWidget {
  final StudySchedule schedule;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onRegenerate;
  final VoidCallback onDelete;

  const _ScheduleCard({
    required this.schedule,
    required this.onTap,
    required this.onEdit,
    required this.onRegenerate,
    required this.onDelete,
  });

  /// Progression de la période : 0.0 → 1.0
  double get _progress {
    final now = DateTime.now();
    final start = schedule.periodStart;
    final end = schedule.periodEnd;
    if (now.isBefore(start)) return 0.0;
    if (now.isAfter(end)) return 1.0;
    final total = end.difference(start).inMinutes;
    final elapsed = now.difference(start).inMinutes;
    return (elapsed / total).clamp(0.0, 1.0);
  }

  String get _statusLabel {
    final now = DateTime.now();
    if (now.isBefore(schedule.periodStart)) return 'À venir';
    if (now.isAfter(schedule.periodEnd)) return 'Terminé';
    return 'En cours';
  }

  Color _statusColor(AppColorTokens c) {
    final now = DateTime.now();
    if (now.isBefore(schedule.periodStart)) return c.info;
    if (now.isAfter(schedule.periodEnd)) return c.textSecondary;
    return c.success;
  }

  int get _daysLeft {
    final now = DateTime.now();
    if (now.isAfter(schedule.periodEnd)) return 0;
    return schedule.periodEnd.difference(now).inDays + 1;
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final c = context.colors;
    final statusColor = _statusColor(c);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Column(
          children: [
            // ── Contenu principal ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icône avec fond coloré
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    child: Icon(
                      Icons.calendar_month_rounded,
                      color: c.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Infos
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                schedule.titre,
                                style: context.text.titleSmall?.copyWith(
                                  fontSize: 16,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Badge statut
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                              ),
                              child: Text(
                                _statusLabel,
                                style: context.text.labelSmall?.copyWith(
                                  fontSize: 11,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          StudySchedule.dateRangeLabel(
                            schedule.periodStart,
                            schedule.periodEnd,
                          ),
                          style: context.text.bodySmall?.copyWith(
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Chips matières + jours restants
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _chip(
                              context,
                              '${schedule.subjects.length} matière${schedule.subjects.length > 1 ? 's' : ''}',
                              Icons.book_rounded,
                            ),
                            if (_daysLeft > 0)
                              _chip(
                                context,
                                '$_daysLeft j. restant${_daysLeft > 1 ? 's' : ''}',
                                Icons.timer_outlined,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Menu
                  _CardMenu(
                    onEdit: onEdit,
                    onRegenerate: onRegenerate,
                    onDelete: onDelete,
                  ),
                ],
              ),
            ),
            // ── Barre de progression ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Progression',
                        style: context.text.bodySmall?.copyWith(
                          fontSize: 11,
                          color: c.textSecondary,
                        ),
                      ),
                      Text(
                        '${(progress * 100).round()}%',
                        style: context.text.bodySmall?.copyWith(
                          fontSize: 11,
                          color: c.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: c.subtleSurface,
                      valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, String label, IconData icon) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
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
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Menu contextuel de la card ────────────────────────────────────────────────

class _CardMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onRegenerate;
  final VoidCallback onDelete;

  const _CardMenu({
    required this.onEdit,
    required this.onRegenerate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopupMenuButton<String>(
      onSelected: (v) {
        if (v == 'edit') onEdit();
        if (v == 'regen') onRegenerate();
        if (v == 'delete') onDelete();
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      color: c.cardSurface,
      elevation: 8,
      icon: Icon(Icons.more_vert_rounded, color: c.textSecondary, size: 20),
      itemBuilder: (_) => [
        _menuItem(context, 'edit', Icons.edit_outlined, 'Modifier'),
        _menuItem(
          context,
          'regen',
          Icons.auto_awesome_rounded,
          'Régénérer avec l\'IA',
          color: c.primary,
        ),
        const PopupMenuDivider(),
        _menuItem(
          context,
          'delete',
          Icons.delete_outline_rounded,
          'Supprimer',
          color: c.error,
        ),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(
    BuildContext context,
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color ?? context.colors.textPrimary),
          const SizedBox(width: 10),
          Text(
            label,
            style: context.text.bodyMedium?.copyWith(
              color: color ?? context.colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Dialog de régénération ────────────────────────────────────────────────────

class _RegenerationLoadingDialog extends StatefulWidget {
  const _RegenerationLoadingDialog();

  @override
  State<_RegenerationLoadingDialog> createState() =>
      _RegenerationLoadingDialogState();
}

class _RegenerationLoadingDialogState
    extends State<_RegenerationLoadingDialog> {
  int _messageIndex = 0;
  late final Timer _timer;

  final List<String> _messages = [
    'Initialisation de la régénération...',
    'Suppression de l\'ancien planning...',
    'Consultation de l\'IA Ngenou...',
    'Analyse de vos préférences...',
    'Optimisation des plages horaires...',
    'Génération des tâches de révision...',
    'Planification des alarmes...',
    'Finalisation de votre emploi du temps...',
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        setState(() => _messageIndex = (_messageIndex + 1) % _messages.length);
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
        backgroundColor: c.cardSurface,
        contentPadding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                    strokeWidth: 4,
                  ),
                ),
                Icon(Icons.auto_awesome_rounded, size: 26, color: c.primary),
              ],
            ),
            const SizedBox(height: 20),
            Text('Régénération en cours', style: context.text.titleLarge),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              transitionBuilder: (child, anim) =>
                  FadeTransition(opacity: anim, child: child),
              child: Text(
                _messages[_messageIndex],
                key: ValueKey(_messageIndex),
                textAlign: TextAlign.center,
                style: context.text.bodyMedium,
              ),
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: c.primary.withValues(alpha: 0.1),
                valueColor: AlwaysStoppedAnimation<Color>(c.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
