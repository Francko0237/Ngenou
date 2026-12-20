import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/study_task.dart';
import '../../../core/providers/defis_provider.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../tasks/task_format.dart';

class QuotidienTab extends StatelessWidget {
  const QuotidienTab({
    super.key,
    this.defiHeroKey,
    this.tachesSectionKey,
    this.planningSectionKey,
  });

  final GlobalKey? defiHeroKey;
  final GlobalKey? tachesSectionKey;
  final GlobalKey? planningSectionKey;

  @override
  Widget build(BuildContext context) {
    final scheduleProvider = context.watch<ScheduleProvider>();
    final defisProvider = context.watch<DefisProvider>();

    if (context.isDesktop) {
      return _buildDesktopLayout(context, scheduleProvider, defisProvider);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final hPad = w > AppBreakpoints.largeDesktop
            ? w * 0.08
            : w > AppBreakpoints.feedMaxWidth
            ? w * 0.05
            : 18.0;

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── En-tête de section ─────────────────────────────────────────
              Text(
                context.t('daily.title'),
                style: context.text.headlineMedium,
              ),
              const SizedBox(height: 3),
              Text(
                context.t('daily.subtitle'),
                style: context.text.bodySmall,
              ),
              const SizedBox(height: 18),

              // ─── 1. Le Défi du Jour (Hero Card valorisante) ──────────────────
              _buildDefiDuJourHero(context, defisProvider, defiHeroKey),
              const SizedBox(height: 20),

              // ─── 2. Tâches d'aujourd'hui ─────────────────────────────────────
              Row(
                key: tachesSectionKey,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.t('daily.today_tasks'),
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  AppButton(
                    label: context.t('common.see_all'),
                    icon: Icons.arrow_forward_rounded,
                    variant: AppButtonVariant.text,
                    onPressed: () => context.push('/taches'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildTodayTasksSummary(context, scheduleProvider),
              const SizedBox(height: 20),

              // ─── 3. Emploi du temps & Planning ──────────────────────────────
              Row(
                key: planningSectionKey,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.t('daily.schedule_title'),
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  AppButton(
                    label: context.t('common.manage'),
                    icon: Icons.tune_rounded,
                    variant: AppButtonVariant.text,
                    onPressed: () => context.push('/planning'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildPlanningCard(context, scheduleProvider),
              const SizedBox(height: 80),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    ScheduleProvider scheduleProvider,
    DefisProvider defisProvider,
  ) {
    final c = context.colors;
    final showRightPanel = context.isLargeDesktop;
    final session = defisProvider.todaySession;
    final challengeScore = session != null
        ? '${session.score}/${session.total}'
        : '—';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Zone principale : En-tête + Défi du jour + grille 2 colonnes ────
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(28, 22, 24, 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('daily.title'),
                      style: context.text.headlineMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.t('daily.subtitle'),
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: 18),
                    _buildDefiDuJourHero(context, defisProvider, defiHeroKey),
                    const SizedBox(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Colonne gauche : Tâches du jour
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                key: tachesSectionKey,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      context.t('daily.today_tasks'),
                                      style: context.text.titleLarge?.copyWith(
                                        fontSize: 17,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  AppButton(
                                    label: context.t('common.see_all'),
                                    icon: Icons.arrow_forward_rounded,
                                    variant: AppButtonVariant.text,
                                    onPressed: () => context.push('/taches'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              _buildTodayTasksSummary(
                                context,
                                scheduleProvider,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        // Colonne droite : Emploi du temps & Planning
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                key: planningSectionKey,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      context.t('daily.schedule_title'),
                                      style: context.text.titleLarge?.copyWith(
                                        fontSize: 17,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  AppButton(
                                    label: context.t('common.manage'),
                                    icon: Icons.tune_rounded,
                                    variant: AppButtonVariant.text,
                                    onPressed: () => context.push('/planning'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              _buildPlanningCard(context, scheduleProvider),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit (>= 1280 px) ──────────────────────────────
        if (showRightPanel)
          SizedBox(
            width: AppBreakpoints.rightPanelWidth,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 22, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('daily.overview_title'),
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.checklist_rounded,
                          color: c.primary,
                          label: context.t('daily.today_tasks'),
                          value: '${scheduleProvider.todayStudyTaskCount}',
                        ),
                        const SizedBox(height: 8),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.calendar_month_rounded,
                          color: AppBrandPalette.aiAccent,
                          label: context.t('daily.schedule_title'),
                          value: '${scheduleProvider.schedules.length}',
                        ),
                        const SizedBox(height: 8),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.local_fire_department_rounded,
                          color: c.warning,
                          label: context.t('daily.daily_challenge'),
                          value: challengeScore,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.t('daily.quick_actions'),
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppButton(
                          label: context.t('daily.daily_challenge'),
                          icon: Icons.bolt_rounded,
                          fullWidth: true,
                          onPressed: () => context.push('/defis'),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          label: context.t('tasks.new_task_btn'),
                          icon: Icons.add_rounded,
                          variant: AppButtonVariant.tonal,
                          fullWidth: true,
                          onPressed: () =>
                              context.push('/taches', extra: 'add'),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          label: context.t('daily.schedule_title'),
                          icon: Icons.calendar_month_rounded,
                          variant: AppButtonVariant.outlined,
                          fullWidth: true,
                          onPressed: () => context.push('/planning'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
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
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: context.text.titleSmall?.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefiDuJourHero(
    BuildContext context,
    DefisProvider defisProvider, [
    GlobalKey? heroKey,
  ]) {
    final c = context.colors;
    final session = defisProvider.todaySession;
    final hasSession = session != null;
    final isComplete = hasSession && session.completed;
    final score = hasSession ? session.score : 0;
    final total = hasSession ? session.total : 0;

    return Container(
      key: heroKey,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.info, c.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: [
          BoxShadow(
            color: c.info.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => context.push('/defis'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.cardPadding),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppBrandPalette.onGradient.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isComplete
                        ? Icons.emoji_events_rounded
                        : Icons.local_fire_department_rounded,
                    size: 30,
                    color: isComplete ? c.warning : AppBrandPalette.onGradient,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            context.t('daily.daily_challenge'),
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppBrandPalette.onGradient,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isComplete
                                  ? c.success
                                  : AppBrandPalette.onGradient.withValues(
                                      alpha: 0.25,
                                    ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isComplete ? context.t('daily.validated_badge') : '+20 XP',
                              style: context.text.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: AppBrandPalette.onGradient,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isComplete
                            ? context.t('daily.score_reached', {'score': '$score', 'total': '$total'})
                            : hasSession
                            ? context.t('daily.score_progress', {'score': '$score', 'total': '$total'})
                            : context.t('daily.hero_default_sub'),
                        style: context.text.bodySmall?.copyWith(
                          fontSize: 12,
                          color: AppBrandPalette.onGradientMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppBrandPalette.onGradient,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text(
                    isComplete ? context.t('daily.review') : context.t('daily.launch'),
                    style: context.text.labelSmall?.copyWith(
                      fontSize: 12,
                      color: c.primary,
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

  Widget _buildTodayTasksSummary(
    BuildContext context,
    ScheduleProvider scheduleProvider,
  ) {
    final c = context.colors;
    final todayTasks = scheduleProvider.todayStudyTasks;
    final tasks = todayTasks.isNotEmpty
        ? todayTasks
        : scheduleProvider.upcomingStudyTasks;
    final count = scheduleProvider.todayStudyTaskCount;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.checklist_rounded,
                  size: 20,
                  color: c.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count > 0
                          ? context.t('daily.tasks_scheduled', {'count': '$count'})
                          : context.t('daily.no_urgent_tasks'),
                      style: context.text.titleSmall?.copyWith(fontSize: 14),
                    ),
                    Text(
                      count > 0
                          ? context.t('daily.keep_pace')
                          : context.t('daily.plan_now'),
                      style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              AppButton(
                label: context.t('daily.add'),
                icon: Icons.add_rounded,
                variant: AppButtonVariant.outlined,
                onPressed: () => context.push('/taches', extra: 'add'),
              ),
            ],
          ),
          if (tasks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: c.divider),
            const SizedBox(height: 10),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tasks.take(3).length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final task = tasks[i];
                final isCompleted = task.status == TaskStatus.completed;
                return InkWell(
                  onTap: () => context.push('/taches'),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isCompleted
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: isCompleted ? c.success : c.textDisabled,
                        ),
                        const SizedBox(width: AppSpacing.sm + 2),
                        Expanded(
                          child: Text(
                            task.displayTitle,
                            style: context.text.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                              decoration: isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: c.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          todayTasks.isNotEmpty
                              ? TaskFormat.time(task.scheduledAt)
                              : '${TaskFormat.shortDate(task.scheduledAt)} · ${TaskFormat.time(task.scheduledAt)}',
                          style: context.text.labelSmall?.copyWith(
                            color: c.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanningCard(
    BuildContext context,
    ScheduleProvider scheduleProvider,
  ) {
    final c = context.colors;
    final schedulesCount = scheduleProvider.schedules.length;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      onTap: () => context.push('/planning'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppBrandPalette.aiAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              size: 24,
              color: AppBrandPalette.aiAccent,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  schedulesCount > 0
                      ? context.t('daily.slots_configured', {'count': '$schedulesCount'})
                      : context.t('daily.generate_ai_schedule'),
                  style: context.text.titleSmall?.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  context.t('daily.schedule_card_sub'),
                  style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: c.textSecondary,
          ),
        ],
      ),
    );
  }
}
