import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/providers/custom_courses_provider.dart';
import '../../../core/providers/progression_provider.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/services/app_flow_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../modules/modules_registry.dart';

const String _kBaseDismissed = 'ngenou_first_steps_dismissed';
const String _kBaseChatVisited = 'ngenou_first_steps_chat_visited';
const String _kBaseCommunityVisited = 'ngenou_first_steps_community_visited';
const String _kBaseDailyVisited = 'ngenou_first_steps_daily_visited';

// Clés héritées conservées pour compatibilité d'API
const String _kLegacyDismissed = 'ngenou_first_steps_dismissed_v1';
const String _kLegacyChatKey = 'ngenou_first_step_chat_tested_v1';
const String _kLegacyProgKey = 'ngenou_first_step_prog_viewed_v1';

String _uid() => AuthService.currentUser?.id ?? 'guest';

String _scoped(String base, [String? uid]) => '${base}_${uid ?? _uid()}';

class FirstStepsChecklistCard extends StatefulWidget {
  final VoidCallback? onExploreCourses;
  final VoidCallback? onOpenCommunity;
  final VoidCallback? onOpenQuotidien;

  const FirstStepsChecklistCard({
    super.key,
    this.onExploreCourses,
    this.onOpenCommunity,
    this.onOpenQuotidien,
  });

  static const String keyChat = _kBaseChatVisited;
  static const String keyProg = _kLegacyProgKey;
  static const String keyCommunity = _kBaseCommunityVisited;
  static const String keyDaily = _kBaseDailyVisited;

  /// Marque une étape comme effectuée pour l'utilisateur courant.
  static Future<void> markStepDone(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final uid = _uid();
    if (key == _kBaseChatVisited || key == _kLegacyChatKey) {
      await prefs.setBool(_scoped(_kBaseChatVisited, uid), true);
      await prefs.setBool(_kLegacyChatKey, true);
    } else if (key == _kBaseCommunityVisited) {
      await prefs.setBool(_scoped(_kBaseCommunityVisited, uid), true);
    } else if (key == _kBaseDailyVisited) {
      await prefs.setBool(_scoped(_kBaseDailyVisited, uid), true);
    } else if (key == _kLegacyProgKey) {
      await prefs.setBool(_scoped(_kLegacyProgKey, uid), true);
      await prefs.setBool(_kLegacyProgKey, true);
    } else {
      await prefs.setBool(_scoped(key, uid), true);
    }
    AppFlowService.notifyChecklistChanged();
  }

  /// Masque définitivement la checklist pour l'utilisateur courant
  /// (appelé par "Ignorer" ou automatiquement pour les utilisateurs de retour).
  static Future<void> dismissForCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scoped(_kBaseDismissed), true);
    AppFlowService.notifyChecklistChanged();
  }

  /// Réinitialise la checklist pour l'utilisateur courant (depuis Paramètres).
  static Future<void> resetForCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = _uid();
    await prefs.remove(_scoped(_kBaseDismissed, uid));
    await prefs.remove(_scoped(_kBaseChatVisited, uid));
    await prefs.remove(_scoped(_kBaseCommunityVisited, uid));
    await prefs.remove(_scoped(_kBaseDailyVisited, uid));
    await prefs.remove(_scoped(_kLegacyProgKey, uid));
    await prefs.remove(_kLegacyDismissed);
    await prefs.remove('ngenou_first_steps_chat_visited');
    await prefs.remove('ngenou_first_steps_progression_visited');
    AppFlowService.notifyChecklistChanged();
  }

  @override
  State<FirstStepsChecklistCard> createState() =>
      _FirstStepsChecklistCardState();
}

class _FirstStepsChecklistCardState extends State<FirstStepsChecklistCard> {
  bool _isDismissed = false;
  bool _chatVisited = false;
  bool _communityVisited = false;
  bool _dailyVisited = false;
  bool _loaded = false;
  String? _loadedForUid;

  @override
  void initState() {
    super.initState();
    AppFlowService.checklistVersionNotifier.addListener(_loadPrefs);
    _loadPrefs();
  }

  @override
  void dispose() {
    AppFlowService.checklistVersionNotifier.removeListener(_loadPrefs);
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final uid = _uid();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _loadedForUid = uid;
      _isDismissed = prefs.getBool(_scoped(_kBaseDismissed, uid)) ?? false;
      _chatVisited = prefs.getBool(_scoped(_kBaseChatVisited, uid)) ?? false;
      _communityVisited =
          prefs.getBool(_scoped(_kBaseCommunityVisited, uid)) ?? false;
      _dailyVisited = prefs.getBool(_scoped(_kBaseDailyVisited, uid)) ?? false;
      _loaded = true;
    });
  }

  Future<void> _dismiss() async {
    setState(() => _isDismissed = true);
    await FirstStepsChecklistCard.dismissForCurrentUser();
  }

  Future<void> _markVisited(String baseKey) async {
    await FirstStepsChecklistCard.markStepDone(baseKey);
    if (!mounted) return;
    setState(() {
      if (baseKey == _kBaseChatVisited) _chatVisited = true;
      if (baseKey == _kBaseCommunityVisited) _communityVisited = true;
      if (baseKey == _kBaseDailyVisited) _dailyVisited = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = _uid();
    if (_loadedForUid != currentUid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadPrefs();
      });
    }

    if (!_loaded || _isDismissed) {
      return const AnimatedSize(
        duration: AppDurations.normal,
        curve: Curves.easeOutCubic,
        child: SizedBox.shrink(),
      );
    }

    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 1. Cours ouvert ou créé
    final progProvider = context.watch<ProgressionProvider>();
    final customCourses = context.watch<CustomCoursesProvider>();
    bool courseOpened =
        progProvider.progressionGlobale > 0 || customCourses.modules.isNotEmpty;
    if (!courseOpened) {
      for (final matiere in ModulesRegistry.matieres) {
        final pList = progProvider.getProgressions(matiere.id);
        if (pList.any((p) => p.statut == 'en_cours' || p.statut == 'termine')) {
          courseOpened = true;
          break;
        }
      }
    }

    // 4. Quotidien organisé (tâches ou emplois du temps créés)
    final scheduleProvider = context.watch<ScheduleProvider>();
    final dailyOrganized =
        _dailyVisited ||
        scheduleProvider.upcomingTasks.isNotEmpty ||
        scheduleProvider.todayStudyTaskCount > 0 ||
        scheduleProvider.schedules.isNotEmpty;

    final int completedCount =
        (courseOpened ? 1 : 0) +
        (_communityVisited ? 1 : 0) +
        (_chatVisited ? 1 : 0) +
        (dailyOrganized ? 1 : 0);
    final double progressRatio = completedCount / 4.0;
    final bool allDone = completedCount == 4;
    final Color accentColor = allDone ? c.success : c.primary;

    return AnimatedSize(
      duration: AppDurations.normal,
      curve: Curves.easeOutCubic,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: c.cardSurface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: accentColor.withValues(alpha: isDark ? 0.35 : 0.22),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.14 : 0.06),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── En-tête : Badge + Titre + Bouton Ignorer ───────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.20 : 0.11),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Icon(
                    allDone
                        ? Icons.celebration_rounded
                        : Icons.rocket_launch_rounded,
                    color: accentColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        allDone
                            ? context.t('discover.first_steps_done_title')
                            : context.t('discover.first_steps_title'),
                        style: context.text.titleSmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            allDone
                                ? context.t('discover.first_steps_done_sub')
                                : context.t('discover.first_steps_progress_4', {
                                    'done': '$completedCount',
                                  }),
                            style: context.text.bodySmall?.copyWith(
                              color: allDone ? c.success : c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(
                                alpha: isDark ? 0.18 : 0.10,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Text(
                              '${(progressRatio * 100).round()}%',
                              style: context.text.labelSmall?.copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: context.t('discover.first_steps_hide'),
                  child: InkWell(
                    onTap: _dismiss,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.t('discover.first_steps_skip'),
                            style: context.text.labelSmall?.copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: c.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ── Barre de progression animée ────────────────────────────────
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: progressRatio),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    backgroundColor: c.subtleSurface,
                    valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // ── Étape 1 : Cours & dossiers ─────────────────────────────────
            _StepTile(
              isDone: courseOpened,
              icon: Icons.auto_stories_rounded,
              title: context.t('discover.step1_title'),
              subtitle: context.t('discover.step1_sub'),
              actionLabel: context.t('discover.step1_action'),
              onAction: () => widget.onExploreCourses?.call(),
            ),
            const SizedBox(height: 8),

            // ── Étape 2 : Communauté & groupes ─────────────────────────────
            _StepTile(
              isDone: _communityVisited,
              icon: Icons.groups_rounded,
              title: context.t('discover.step_comm_title'),
              subtitle: context.t('discover.step_comm_sub'),
              actionLabel: context.t('discover.step_comm_action'),
              onAction: () async {
                await _markVisited(_kBaseCommunityVisited);
                widget.onOpenCommunity?.call();
              },
            ),
            const SizedBox(height: 8),

            // ── Étape 3 : Ngenou IA ────────────────────────────────────────
            _StepTile(
              isDone: _chatVisited,
              icon: Icons.auto_awesome_rounded,
              title: context.t('discover.step2_title'),
              subtitle: context.t('discover.step2_sub'),
              actionLabel: context.t('discover.step2_action'),
              onAction: () async {
                await _markVisited(_kBaseChatVisited);
                if (context.mounted) {
                  context.push('/ngenou-chat');
                }
              },
            ),
            const SizedBox(height: 8),

            // ── Étape 4 : Quotidien, tâches & planning ─────────────────────
            _StepTile(
              isDone: dailyOrganized,
              icon: Icons.calendar_month_rounded,
              title: context.t('discover.step_daily_title'),
              subtitle: context.t('discover.step_daily_sub'),
              actionLabel: context.t('discover.step_daily_action'),
              onAction: () async {
                await _markVisited(_kBaseDailyVisited);
                if (widget.onOpenQuotidien != null) {
                  widget.onOpenQuotidien!();
                } else if (context.mounted) {
                  context.push('/taches');
                }
              },
            ),

            if (allDone) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _dismiss,
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: Text(
                    context.t('discover.first_steps_cta'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: c.success,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  final bool isDone;
  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _StepTile({
    required this.isDone,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDone
        ? c.success.withValues(alpha: isDark ? 0.12 : 0.08)
        : c.subtleSurface;
    final borderColor = isDone ? c.success.withValues(alpha: 0.35) : c.border;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: InkWell(
        onTap: onAction,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDone ? c.success : c.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isDone ? Icons.check_rounded : icon,
                  size: 17,
                  color: isDone ? Colors.white : c.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.bodyMedium?.copyWith(
                        fontSize: 13.2,
                        fontWeight: FontWeight.w700,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                        color: isDone ? c.textSecondary : c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                        fontSize: 11.6,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (!isDone) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        actionLabel,
                        style: context.text.labelSmall?.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 15,
                        color: c.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
