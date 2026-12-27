import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/defis_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/providers/projets_provider.dart';
import '../../core/providers/schedule_provider.dart';
import '../../core/models/social_group.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/ngenou_branded_loader.dart';
import '../accueil/widgets/first_steps_checklist_card.dart';

/// Vérifie si la synchronisation initiale bloquante doit être affichée pour l'utilisateur actuel.
Future<bool> shouldShowInitialSync() async {
  if (!AuthService.isAuthenticated) return false;
  final user = AuthService.currentUser;
  if (user == null) return false;
  final prefs = await SharedPreferences.getInstance();
  final key = 'ngenou_initial_sync_done_${user.id}';
  return !(prefs.getBool(key) ?? false);
}

/// Marque la synchronisation initiale comme effectuée avec succès pour cet utilisateur.
Future<void> markInitialSyncDone() async {
  final user = AuthService.currentUser;
  if (user == null) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('ngenou_initial_sync_done_${user.id}', true);
}

/// Réinitialise l'état de synchronisation initiale (ex. à la déconnexion ou pour un test).
Future<void> resetInitialSync([String? userId]) async {
  final prefs = await SharedPreferences.getInstance();
  final uid = userId ?? AuthService.currentUser?.id;
  if (uid != null) {
    await prefs.remove('ngenou_initial_sync_done_$uid');
  }
}

/// Écran de séquestration bloquant pendant la synchronisation initiale.
/// Empêche l'accès à l'application tant que les données du compte n'ont pas été
/// rapatriées depuis le cloud Supabase vers la base locale SQLite.
class InitialSyncOverlay extends StatefulWidget {
  final Future<void> Function()? onDone;

  const InitialSyncOverlay({super.key, this.onDone});

  @override
  State<InitialSyncOverlay> createState() => _InitialSyncOverlayState();
}

class _InitialSyncOverlayState extends State<InitialSyncOverlay> {
  int _currentStep = 0;
  String _statusMessage = AppL10n.tr('splash.sync_init');
  bool _canSkipOffline = false;
  Timer? _offlineTimer;
  Timer? _stepTimer;
  bool _isCompleted = false;

  List<String> get _steps => [
    AppL10n.tr('splash.sync_step_0'),
    AppL10n.tr('splash.sync_step_1'),
    AppL10n.tr('splash.sync_step_2'),
    AppL10n.tr('splash.sync_step_3'),
    AppL10n.tr('splash.sync_step_4'),
  ];

  @override
  void initState() {
    super.initState();
    // Après 8 secondes, permettre de continuer hors-ligne si le réseau est lent
    _offlineTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_isCompleted) {
        setState(() => _canSkipOffline = true);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startInitialSync();
    });
  }

  @override
  void dispose() {
    _offlineTimer?.cancel();
    _stepTimer?.cancel();
    super.dispose();
  }

  Future<void> _startInitialSync() async {
    try {
      _advanceStep(0, AppL10n.tr('splash.sync_connecting'));

      _stepTimer = Timer(const Duration(milliseconds: 700), () {
        if (mounted && !_isCompleted) {
          _advanceStep(1, AppL10n.tr('splash.sync_downloading'));
        }
      });

      // Lancement de la synchronisation complète
      await SyncService.instance.syncAll().timeout(
        const Duration(seconds: 25),
        onTimeout: () => debugPrint('Initial sync timeout — poursuite'),
      );

      if (!mounted) return;
      _advanceStep(2, AppL10n.tr('splash.sync_updating'));
      await Future.delayed(const Duration(milliseconds: 400));

      if (!mounted) return;
      _advanceStep(3, AppL10n.tr('splash.sync_restoring'));

      // Rechargement immédiat des providers avec les données fraîches
      if (mounted) {
        try {
          await TeacherCoursesService.syncPublicCourseIds();
          if (mounted) await context.read<CustomCoursesProvider>().loadCustomCourses();
          if (mounted) await context.read<ProjetsProvider>().loadProjets();
          if (mounted) await context.read<ScheduleProvider>().load();
          if (mounted) context.read<ScheduleProvider>().rescheduleAllTasks();
          if (mounted) await context.read<ProgressionProvider>().loadAllProgressions();
          if (mounted) await context.read<DefisProvider>().loadTodaySession();
        } catch (e) {
          debugPrint('Erreur reload providers sync : $e');
        }
      }

      // Préchargement social en parallèle (groupes, invitations, amis, DM)
      // pour que les onglets soient prêts dès l'arrivée dans l'app.
      try {
        await Future.wait([
          SocialGroupsService.fetchVisibleGroups(forceRefresh: true)
              .timeout(const Duration(seconds: 7))
              .catchError((_) => const <SocialGroup>[]),
          SocialGroupsService.fetchMyInvitations(forceRefresh: true)
              .timeout(const Duration(seconds: 7))
              .catchError((_) => const <GroupInvitationItem>[]),
          SocialFriendsService.fetchMyFriendships(forceRefresh: true)
              .timeout(const Duration(seconds: 7))
              .catchError((_) => const <FriendshipEntry>[]),
          DirectMessagesService.fetchConversations()
              .timeout(const Duration(seconds: 7))
              .catchError((_) => const <DirectConversationSummary>[]),
        ]);
      } catch (_) {}
      AppFlowService.notifySocialDataChanged();

      if (!mounted) return;
      _advanceStep(4, AppL10n.tr('splash.sync_ready'));
      await Future.delayed(const Duration(milliseconds: 600));

      // Marquer la sync initiale comme achevée
      await markInitialSyncDone();

      // Utilisateur de retour (déjà onboardé, données restaurées ou compte > 24h) :
      // on laisse toujours l'OnboardingPage s'afficher après la synchronisation,
      // mais on masque la checklist et les tutoriels débutant pour un ancien compte.
      final isReturning = await AuthService.isReturningAccount();
      AuthService.clearFreshSignUpFlag();
      if (isReturning) {
        await FirstStepsChecklistCard.dismissForCurrentUser();
        await TutorialService.markAllDoneForCurrentUser();
        final name = await AuthService.getUsername();
        AppFlowService.setPendingWelcomeBack(name);
      }

      if (mounted) {
        setState(() => _isCompleted = true);
        await Future.delayed(const Duration(milliseconds: 300));
        if (widget.onDone != null) {
          await widget.onDone!();
        }
      }
    } catch (e) {
      debugPrint('Erreur dans _startInitialSync : $e');
      if (mounted) {
        setState(() => _canSkipOffline = true);
      }
    }
  }

  void _advanceStep(int stepIndex, String message) {
    if (mounted) {
      setState(() {
        _currentStep = stepIndex;
        _statusMessage = message;
      });
    }
  }

  Future<void> _skipOffline() async {
    await markInitialSyncDone();
    if (widget.onDone != null) {
      await widget.onDone!();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final progressValue =
        _isCompleted ? 1.0 : (_currentStep + 1) / _steps.length;
    final progressPercent = (progressValue * 100).round();

    return PopScope(
      canPop: false, // Bloquer le bouton retour physique pendant la synchronisation
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // ── Signature de marque Ngenou ───────────────────────────
                    NgenouBrandSignature(
                      label: context.t('splash.sync_brand_badge'),
                      accentColor: _isCompleted ? c.success : c.primary,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // ── Médaillon officiel animé Ngenou ──────────────────────
                    NgenouBrandMedallion(
                      size: 124,
                      badgeIcon: Icons.cloud_sync_rounded,
                      completed: _isCompleted,
                    ),
                    const SizedBox(height: AppSpacing.lg + 4),

                    // ── Titre & Explication ──────────────────────────────────
                    Text(
                      _isCompleted
                          ? context.t('splash.sync_done_title')
                          : context.t('splash.sync_title'),
                      textAlign: TextAlign.center,
                      style: context.text.headlineMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      context.t('splash.sync_sub'),
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(height: 1.45),
                    ),
                    const SizedBox(height: 28),

                    // ── Carte des étapes ────────────────────────────────────
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 20,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (_isCompleted)
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: c.success,
                                )
                              else
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      c.primary,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: AppDurations.normal,
                                  child: Align(
                                    key: ValueKey(_statusMessage),
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _statusMessage,
                                      style: context.text.labelLarge?.copyWith(
                                        color: _isCompleted
                                            ? c.success
                                            : c.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: (_isCompleted ? c.success : c.primary)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  '$progressPercent%',
                                  style: context.text.labelSmall?.copyWith(
                                    color: _isCompleted ? c.success : c.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          NgenouShimmerProgressBar(
                            value: progressValue,
                            color: _isCompleted ? c.success : c.primary,
                            height: 7,
                          ),
                          const SizedBox(height: 18),
                          Divider(height: 1, color: c.divider),
                          const SizedBox(height: 14),

                          // Liste des étapes avec indicateurs animés
                          ...List.generate(_steps.length, (index) {
                            final isDone = _currentStep > index || _isCompleted;
                            final isCurrent =
                                _currentStep == index && !_isCompleted;

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: AppDurations.normal,
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isDone
                                          ? c.success.withValues(alpha: 0.14)
                                          : (isCurrent
                                                ? c.primaryContainer
                                                : c.subtleSurface),
                                      border: Border.all(
                                        color: isDone
                                            ? c.success
                                            : (isCurrent
                                                  ? c.primary
                                                  : c.border),
                                        width: 1.4,
                                      ),
                                    ),
                                    child: Center(
                                      child: isDone
                                          ? Icon(
                                              Icons.check_rounded,
                                              size: 13,
                                              color: c.success,
                                            )
                                          : (isCurrent
                                                ? Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: c.primary,
                                                    ),
                                                  )
                                                : null),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _steps[index],
                                      style: context.text.bodyMedium?.copyWith(
                                        fontWeight: isCurrent
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isDone
                                            ? c.textSecondary
                                            : (isCurrent
                                                ? c.textPrimary
                                                : c.textDisabled),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),

                    // ── Bouton de secours (hors-ligne) ───────────────────────
                    if (_canSkipOffline && !_isCompleted) ...[
                      const SizedBox(height: AppSpacing.lg),
                      AppButton(
                        label: context.t('splash.sync_continue_offline'),
                        icon: Icons.offline_bolt_rounded,
                        variant: AppButtonVariant.text,
                        color: c.textSecondary,
                        onPressed: _skipOffline,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
