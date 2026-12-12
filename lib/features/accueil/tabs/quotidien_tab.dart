import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/models/study_task.dart';
import '../../../core/providers/defis_provider.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';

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
              Text('Mon Quotidien 📅', style: context.text.headlineMedium),
              const SizedBox(height: 3),
              Text(
                'Organisation, tâches et discipline de révision',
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
                    "Tâches d'aujourd'hui",
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  AppButton(
                    label: 'Tout voir',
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
                    'Emploi du temps & Planning',
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  AppButton(
                    label: 'Gérer',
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
                            'Défi Quotidien',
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
                              isComplete ? 'Validé 🎉' : '+20 XP',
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
                            ? 'Score : $score/$total — Objectif du jour atteint !'
                            : hasSession
                            ? '$score/$total réussis · Cliquez pour terminer'
                            : '3 minutes • 5 questions rapides générées par IA',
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
                    isComplete ? 'Revoir' : 'Lancer ▶',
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
    final tasks = scheduleProvider.upcomingTasks;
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
                          ? '$count tâche${count > 1 ? 's' : ''} programmée${count > 1 ? 's' : ''}'
                          : 'Aucune tâche urgente',
                      style: context.text.titleSmall?.copyWith(fontSize: 14),
                    ),
                    Text(
                      count > 0
                          ? 'Gardez le cap pour votre révision'
                          : 'Planifiez votre travail dès maintenant',
                      style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              AppButton(
                label: 'Ajouter',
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
                      ? '$schedulesCount créneau${schedulesCount > 1 ? 'x' : ''} configuré${schedulesCount > 1 ? 's' : ''}'
                      : 'Générer un emploi du temps IA',
                  style: context.text.titleSmall?.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  'Rappels automatiques et calendrier hebdomadaire',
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
