import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/providers/locale_provider.dart';
import 'core/providers/theme_provider.dart';
import 'core/providers/schedule_provider.dart';
import 'core/providers/custom_courses_provider.dart';
import 'core/providers/projets_provider.dart';
import 'core/models/study_task.dart';
import 'core/services/schedule_notification_service.dart';
import 'core/services/widget_intent_service.dart';
import 'core/theme/app_theme.dart';
import 'core/services/tts_service.dart';
import 'core/models/score.dart';
import 'core/services/resultat_cache.dart';
import 'modules/modules_registry.dart';

import 'features/accueil/accueil_page.dart';
import 'features/accueil/ai_global_chat_page.dart';
import 'features/cours/cours_list_page.dart';
import 'features/cours/lecon_page.dart';
import 'features/exercice/exercice_page.dart';
import 'features/exercice/resultat_page.dart';
import 'features/terminal/terminal_page.dart';
import 'features/terminal/fichiers_page.dart';
import 'features/progression/progression_page.dart';
import 'features/parametres/parametres_page.dart';
import 'features/defis/daily_defis_page.dart';
import 'features/course_builder/course_builder_wizard_page.dart';
import 'features/course_builder/shared_courses_inbox_page.dart';
import 'features/planning/planning_page.dart';
import 'features/planning/widgets/task_alarm_dialog.dart';
import 'features/tasks/tasks_hub_page.dart';
import 'features/splash/splash_screen.dart';
import 'features/splash/brand_setup_page.dart';
import 'features/splash/onboarding_page.dart';
import 'features/splash/initial_sync_overlay.dart';
import 'features/auth/login_page.dart';
import 'features/auth/account_setup_page.dart';
import 'features/parent/parent_child_detail_page.dart';
import 'features/catalogue/catalogue_courses_page.dart';
import 'features/admin/admin_command_center_page.dart';
import 'features/enseignant/enseignant_dashboard_page.dart';
import 'features/extensions/extensions_manager_page.dart';
import 'features/extensions/extension_host_page.dart';
import 'features/social/call_screen_page.dart';
import 'features/social/friends_page.dart';
import 'features/social/groups_page.dart';
import 'features/social/widgets/call_overlay.dart';
import 'core/services/call_service.dart';
import 'core/services/push_notification_service.dart';
import 'features/social/notifications_page.dart';
import 'features/games/games_hub_page.dart';
import 'core/services/app_flow_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/presence_service.dart';
import 'core/services/social_unread_service.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Listenable qui notifie GoRouter à chaque changement d'état Supabase Auth
/// (connexion, déconnexion, callback OAuth…).
class _SupabaseAuthNotifier extends ChangeNotifier {
  _SupabaseAuthNotifier() {
    Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) {
        notifyListeners();
      },
      onError: (_) {},
    );
  }
}

final _authNotifier = _SupabaseAuthNotifier();

final GoRouter _router = GoRouter(
  navigatorKey: rootNavigatorKey,
  refreshListenable: _authNotifier,
  redirect: (context, state) {
    final isLoggedIn = AuthService.isAuthenticated;
    final isOnLogin = state.matchedLocation == '/login';

    // Pas connecté et pas déjà sur /login → rediriger vers /login
    if (!isLoggedIn && !isOnLogin) return '/login';

    // Connecté et sur /login → rediriger vers l'accueil
    if (isLoggedIn && isOnLogin) return '/';

    return null; // pas de redirection
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(
      path: '/account-setup',
      builder: (context, state) => AccountSetupPage(
        initialTeacherMode: state.uri.queryParameters['mode'] == 'teacher',
      ),
    ),
    GoRoute(
      path: '/parent/child/:studentId',
      builder: (context, state) {
        final extra = state.extra is Map<String, dynamic>
            ? state.extra as Map<String, dynamic>
            : null;
        return ParentChildDetailPage(
          studentId: state.pathParameters['studentId']!,
          initialName: extra?['username'] as String?,
          initialAvatarUrl: extra?['avatar_url'] as String?,
          initialGrade: extra?['school_grade'] as String?,
          initialLevel: extra?['school_level'] as String?,
        );
      },
    ),
    GoRoute(path: '/', builder: (context, state) => const AccueilPage()),
    GoRoute(
      path: '/ngenou-chat',
      builder: (context, state) {
        final extra = state.extra is Map<String, String?>
            ? state.extra as Map<String, String?>
            : null;
        return AiGlobalChatPage(
          quotedAuthor: extra?['author'],
          quotedTitle: extra?['title'],
          quotedBody: extra?['body'],
        );
      },
    ),
    GoRoute(
      path: '/cours/:matiereId',
      builder: (context, state) =>
          CoursListPage(matiereId: state.pathParameters['matiereId']!),
    ),
    GoRoute(
      path: '/cours/:matiereId/:notionId',
      builder: (context, state) {
        final openChat = state.uri.queryParameters['openChat'] == 'true';
        return LeconPage(
          matiereId: state.pathParameters['matiereId']!,
          notionId: state.pathParameters['notionId']!,
          openChat: openChat,
        );
      },
    ),
    GoRoute(
      path: '/exercice/:matiereId/:notionId/:index',
      builder: (context, state) {
        return ExercicePage(
          matiereId: state.pathParameters['matiereId']!,
          notionId: state.pathParameters['notionId']!,
          index: int.parse(state.pathParameters['index']!),
          currentScore:
              int.tryParse(state.uri.queryParameters['score'] ?? '0') ?? 0,
        );
      },
    ),
    GoRoute(
      path: '/resultat',
      builder: (context, state) {
        Score? score;
        if (state.extra is Score) {
          score = state.extra as Score;
        } else {
          final mId = state.uri.queryParameters['matiereId'];
          final nId = state.uri.queryParameters['notionId'];
          final sc = int.tryParse(state.uri.queryParameters['score'] ?? '');
          final tot = int.tryParse(state.uri.queryParameters['total'] ?? '');
          if (mId != null && nId != null && sc != null && tot != null) {
            score = Score(
              matiereId: mId,
              notionId: nId,
              exerciceId: '',
              score: sc,
              total: tot,
              pourcentage: tot > 0 ? (sc / tot) * 100 : 0.0,
              dateTentative: DateTime.now(),
              tentativeNum: 1,
            );
          } else {
            score = ResultatCache.lastScore;
          }
        }

        if (score != null) {
          ResultatCache.lastScore = score;
          return ResultatPage(score: score);
        }

        // Si vraiment aucun score disponible, redirection vers l'accueil
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go('/');
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    ),
    GoRoute(
      path: '/terminal',
      builder: (context, state) => const TerminalPage(),
    ),
    GoRoute(
      path: '/fichiers',
      builder: (context, state) => const FichiersPage(),
    ),
    GoRoute(
      path: '/progression',
      builder: (context, state) => const ProgressionPage(),
    ),
    GoRoute(
      path: '/parametres',
      builder: (context, state) => const ParametresPage(),
    ),
    GoRoute(
      path: '/defis',
      builder: (context, state) => const DailyDefisPage(),
    ),
    GoRoute(
      path: '/planning',
      builder: (context, state) => const PlanningPage(),
    ),
    GoRoute(
      path: '/taches',
      builder: (context, state) {
        final openAdd = state.extra == 'add';
        return TasksHubPage(openAddOnStart: openAdd);
      },
    ),
    GoRoute(
      path: '/course-builder',
      builder: (context, state) => const CourseBuilderWizardPage(),
    ),
    GoRoute(
      path: '/shared-courses',
      builder: (context, state) => const SharedCoursesInboxPage(),
    ),
    GoRoute(
      path: '/catalogue',
      builder: (context, state) => const CatalogueCoursesPage(),
    ),
    GoRoute(
      path: '/enseignant',
      builder: (context, state) => const EnseignantDashboardPage(),
    ),
    GoRoute(
      path: '/admin',
      builder: (context, state) => const AdminCommandCenterPage(),
    ),
    GoRoute(
      path: '/extensions',
      builder: (context, state) => const ExtensionsManagerPage(),
    ),
    GoRoute(
      path: '/extensions/host/:id',
      builder: (context, state) =>
          ExtensionHostPage(extensionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/games',
      builder: (context, state) =>
          GamesHubPage(initialGameId: state.uri.queryParameters['open']),
    ),
  ],
);

/// Navigue vers le cours correspondant à la tâche.
/// Si le matiereId n'est pas un module connu (tâche manuelle, ID invalide, etc.)
/// on affiche un dialog de sélection de cours.
Future<void> _navigateToTaskCourse(BuildContext context, StudyTask task) async {
  // S'assurer que les cours custom sont chargés avant de vérifier
  final customProvider = context.read<CustomCoursesProvider>();
  if (!customProvider.isLoaded) {
    await customProvider.loadCustomCourses();
  }
  if (!context.mounted) return;

  final matiereId = task.matiereId;
  const noCoursIds = {'manual', 'life_rhythm', ''};

  final hasModule =
      !noCoursIds.contains(matiereId) &&
      ModulesRegistry.getNotions(matiereId).isNotEmpty;

  if (hasModule) {
    context.push('/cours/$matiereId');
    return;
  }

  // Pas de cours direct : proposer un sélecteur
  final allMatieres = ModulesRegistry.matieres;
  if (allMatieres.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Aucun cours disponible. Importez un cours d\'abord.'),
        duration: Duration(seconds: 3),
      ),
    );
    return;
  }

  // Dialog de sélection du cours à réviser
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Choisir un cours à réviser'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: allMatieres.length,
          itemBuilder: (_, i) {
            final m = allMatieres[i];
            return ListTile(
              leading: const Icon(Icons.menu_book_rounded),
              title: Text(m.nom),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/cours/${m.id}');
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
}

Future<void> _handleAlarmNotification(
  BuildContext context,
  StudyTask task,
  String action,
) async {
  await ScheduleNotificationService.dismissTaskNotifications(task.id);

  final customProvider = context.read<CustomCoursesProvider>();
  if (!customProvider.isLoaded) {
    await customProvider.loadCustomCourses();
  }

  final provider = context.read<ScheduleProvider>();

  if (action == 'dismiss' || action == 'cancel' || action == 'manage') {
    ScheduleNotificationService.acknowledgeTask(task.id);
    return;
  }
  if (action == 'snooze') {
    ScheduleNotificationService.clearTaskAcknowledgement(task.id);
    await provider.snoozeTask(task.id);
    return;
  }
  if (action == 'revise') {
    ScheduleNotificationService.acknowledgeTask(task.id);
    await provider.completeTask(task.id);
    if (!context.mounted) return;
    await _navigateToTaskCourse(context, task);
    return;
  }

  // action == 'open' : l'utilisateur a tapé sur la notification principale
  // → on affiche le dialog et on attend sa réponse
  if (!context.mounted) return;
  final choice = await showTaskAlarmDialog(context, task);

  // L'utilisateur a interagi — on acknowledge maintenant
  ScheduleNotificationService.acknowledgeTask(task.id);
  await ScheduleNotificationService.dismissTaskNotifications(task.id);

  if (!context.mounted || choice == null) return;

  switch (choice) {
    case 'revise':
      await provider.completeTask(task.id);
      await _navigateToTaskCourse(context, task);
    case 'snooze':
      ScheduleNotificationService.clearTaskAcknowledgement(task.id);
      await provider.snoozeTask(task.id);
    case 'dismiss':
      break;
  }
}

void setupScheduleAlarms() {
  ScheduleNotificationService.onSocialNotificationTap = (payload) async {
    BuildContext? navContext;
    for (int i = 0; i < 30; i++) {
      navContext = rootNavigatorKey.currentContext;
      if (navContext != null) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (navContext == null || !navContext.mounted) return;
    final kind = payload['__kind']?.toString() ?? 'social';
    if (kind == 'call') {
      if (CallService.instance.hasActiveCall) {
        CallService.instance.setMinimized(false);
        Navigator.of(navContext).push(
          MaterialPageRoute(builder: (_) => const CallScreenPage()),
        );
      }
      return;
    }
    final page = switch (kind) {
      'dm' => const FriendsPage(),
      'group' => const GroupsPage(),
      _ => const NotificationsPage(),
    };
    Navigator.of(navContext).push(MaterialPageRoute(builder: (_) => page));
  };

  ScheduleNotificationService.onAlarmAction = (task, action) async {
    // Attendre que le Navigator soit disponible (max 3 secondes)
    BuildContext? navContext;
    for (int i = 0; i < 30; i++) {
      navContext = rootNavigatorKey.currentContext;
      if (navContext != null) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (navContext == null) return;
    await _handleAlarmNotification(navContext, task, action);
  };
}

class NgenouApp extends StatefulWidget {
  const NgenouApp({super.key});

  @override
  State<NgenouApp> createState() => _NgenouAppState();
}

class _NgenouAppState extends State<NgenouApp> with WidgetsBindingObserver {
  StreamSubscription<String>? _widgetActionSub;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      setupScheduleAlarms();
      if (mounted) {
        await context.read<CustomCoursesProvider>().loadCustomCourses();
        await context.read<ProjetsProvider>().loadProjets();
      }
      if (mounted) {
        await context.read<ScheduleProvider>().load();
        await context.read<ScheduleProvider>().checkDueTasks();
      }

      // handleLaunchNotification APRÈS que tout est chargé et que le
      // Navigator est disponible.
      await Future.delayed(const Duration(milliseconds: 200));
      try {
        await ScheduleNotificationService.handleLaunchNotification();
      } catch (e) {
        debugPrint('handleLaunchNotification error (non-fatal): $e');
      }

      // Vérifier si l'app a été ouverte depuis un widget du bureau (démarrage à froid)
      await Future.delayed(const Duration(milliseconds: 100));
      _handleWidgetIntent();

      // Écouter les actions widget en temps réel (app déjà ouverte)
      _widgetActionSub = WidgetIntentService.instance.onAction.listen((action) {
        _navigateForWidgetAction(action);
      });
    });
  }

  Future<void> _handleWidgetIntent() async {
    try {
      final action = await WidgetIntentService.instance.getInitialAction();
      if (action == null) return;
      _navigateForWidgetAction(action);
    } catch (e) {
      debugPrint('_handleWidgetIntent error (non-fatal): $e');
    }
  }

  void _navigateForWidgetAction(String action) {
    if (!mounted) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    if (action == 'open_tasks' || action == 'add_task') {
      ctx.push('/taches', extra: action == 'add_task' ? 'add' : null);
    } else if (action == 'open_defis') {
      ctx.push('/defis');
    }
  }

  @override
  void dispose() {
    _widgetActionSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    if (mounted) {
      context.read<LocaleProvider>().handleSystemLocalesChanged(locales);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ScheduleProvider>().checkDueTasks();
    }
    // Stopper la lecture TTS quand l'app passe en arrière-plan ou est interrompue
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      TtsService.instance.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return const SplashOverlay(child: _NgenouAppShell());
  }
}

class _NgenouAppShell extends StatefulWidget {
  const _NgenouAppShell();

  @override
  State<_NgenouAppShell> createState() => _NgenouAppShellState();
}

class _NgenouAppShellState extends State<_NgenouAppShell> {
  // false par défaut — on n'affiche rien tant que le check async n'est pas terminé.
  bool _showInitialSync = false;
  bool _showBrandSetup = false;
  bool _showOnboarding = false;
  // Devient true quand _initOverlays() a fini : empêche tout flash avant de savoir
  // quel overlay afficher (ou aucun).
  bool _overlayReady = false;
  bool _checkingOverlays = false;
  bool _recheckQueued = false;
  StreamSubscription<AuthState>? _authSub;

  void _syncBlockingFlag() {
    AppFlowService.setShellOverlayActive(
      !_overlayReady || _showInitialSync || _showOnboarding || _showBrandSetup,
    );
  }

  @override
  void initState() {
    super.initState();
    _syncBlockingFlag();
    _initOverlays();

    // Re-vérifier les overlays et synchroniser la présence temps réel.
    if (AuthService.isAuthenticated) {
      PresenceService.instance.start();
      SocialUnreadService.instance.start();
      CallService.instance.start();
      unawaited(PushNotificationService.instance.syncTokenForCurrentUser());
    }
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedIn ||
          (state.event == AuthChangeEvent.initialSession &&
              AuthService.isAuthenticated)) {
        PresenceService.instance.start();
        SocialUnreadService.instance.start();
        CallService.instance.start();
        unawaited(PushNotificationService.instance.syncTokenForCurrentUser());
        if (state.event == AuthChangeEvent.signedIn) {
          // Masquer immédiatement l'accueil avant tout appel réseau pour éviter
          // que l'utilisateur navigue dans l'app avant l'écran de synchronisation.
          if (mounted) {
            setState(() {
              _overlayReady = false;
              _showInitialSync = false;
              _showOnboarding = false;
              _showBrandSetup = false;
            });
            _syncBlockingFlag();
          }
          _checkAllOverlays(verifyRemoteSession: false);
        }
      } else if (state.event == AuthChangeEvent.signedOut) {
        PresenceService.instance.stop();
        SocialUnreadService.instance.stop();
        CallService.instance.stop();
        unawaited(PushNotificationService.instance.removeCurrentTokenOnSignOut());
        if (mounted) {
          setState(() {
            _showInitialSync = false;
            _showOnboarding = false;
            _showBrandSetup = false;
            _overlayReady = true;
          });
          _syncBlockingFlag();
        }
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _initOverlays() async {
    await _checkAllOverlays();
  }

  /// Vérifie la synchronisation initiale en priorité absolue (séquestration),
  /// puis l'onboarding, puis les permissions (uniquement une fois connecté).
  Future<void> _checkAllOverlays({bool verifyRemoteSession = true}) async {
    if (_checkingOverlays) {
      _recheckQueued = true;
      return;
    }
    _checkingOverlays = true;
    AppFlowService.setShellOverlayActive(true);

    try {
      if (!AuthService.isAuthenticated) {
        if (mounted) {
          setState(() {
            _showInitialSync = false;
            _showOnboarding = false;
            _showBrandSetup = false;
            _overlayReady = true;
          });
          _syncBlockingFlag();
        }
        return;
      }

      if (verifyRemoteSession) {
        final valid = await AuthService.verifySessionOrReset();
        if (!valid) {
          if (mounted) {
            setState(() {
              _showInitialSync = false;
              _showOnboarding = false;
              _showBrandSetup = false;
              _overlayReady = true;
            });
            _syncBlockingFlag();
          }
          return;
        }
      }

      final needsSync = await shouldShowInitialSync();
      if (needsSync) {
        if (mounted) {
          setState(() {
            _showInitialSync = true;
            _showOnboarding = false;
            _showBrandSetup = false;
            _overlayReady = true;
          });
          _syncBlockingFlag();
        }
        return;
      }

      final needsOnboarding = await shouldShowOnboarding();
      if (needsOnboarding) {
        if (mounted) {
          setState(() {
            _showInitialSync = false;
            _showOnboarding = true;
            _showBrandSetup = false;
            _overlayReady = true;
          });
          _syncBlockingFlag();
        }
        return;
      }

      final showBrand = await shouldShowBrandSetup();
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) {
        setState(() {
          _showInitialSync = false;
          _showOnboarding = false;
          _showBrandSetup = showBrand;
          _overlayReady = true;
        });
        _syncBlockingFlag();
      }
    } finally {
      _checkingOverlays = false;
      if (_recheckQueued && mounted) {
        _recheckQueued = false;
        unawaited(_checkAllOverlays());
      }
    }
  }

  Future<void> _checkBrandSetup() async {
    final show = await shouldShowBrandSetup();
    if (mounted) {
      setState(() => _showBrandSetup = show);
      _syncBlockingFlag();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final localeProvider = context.watch<LocaleProvider>();

    return MaterialApp.router(
      title: 'Ngenou',
      debugShowCheckedModeBanner: false,
      locale: localeProvider.locale,
      supportedLocales: LocaleProvider.supportedLanguages
          .map((l) => Locale(l.code))
          .toList(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: themeProvider.themeMode,
      theme: AppTheme.buildLight(themeProvider.accentLight),
      darkTheme: AppTheme.buildDark(themeProvider.accentDark),
      routerConfig: _router,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();

        return Stack(
          children: [
            content,
            // Couverture neutre pendant le check async (prévient tout flash)
            // Reste présente mais avec fondu de sortie une fois _overlayReady
            _LoadingCover(visible: !_overlayReady),

            // 1. Synchronisation initiale bloquante (séquestration prioritaire)
            if (_overlayReady && _showInitialSync)
              Directionality(
                textDirection: localeProvider.textDirection,
                child: InitialSyncOverlay(
                  onDone: () async {
                    if (mounted) {
                      setState(() => _showInitialSync = false);
                      await _checkAllOverlays();
                    }
                  },
                ),
              ),

            // 2. Onboarding guidé (premier lancement uniquement, après sync)
            if (_overlayReady && !_showInitialSync && _showOnboarding)
              Directionality(
                textDirection: localeProvider.textDirection,
                child: OnboardingPage(
                  onDone: () async {
                    if (!mounted) return;
                    setState(() => _showOnboarding = false);
                    _syncBlockingFlag();
                    await _checkBrandSetup();
                  },
                ),
              ),

            // 3. Permissions Android (après sync et onboarding)
            if (_overlayReady &&
                !_showInitialSync &&
                !_showOnboarding &&
                _showBrandSetup)
              Directionality(
                textDirection: localeProvider.textDirection,
                child: BrandSetupPage(
                  onDone: () {
                    setState(() => _showBrandSetup = false);
                    _syncBlockingFlag();
                  },
                ),
              ),

            // 4. Overlay global d'appels entrants & pilule minimisée
            Directionality(
              textDirection: localeProvider.textDirection,
              child: GlobalCallOverlay(navigatorKey: rootNavigatorKey),
            ),
          ],
        );
      },
    );
  }
}

/// Couverture opaque animée affichée pendant le check async des overlays.
/// Fond identique au thème → pas de flash, fondu de sortie de 350 ms.
class _LoadingCover extends StatefulWidget {
  final bool visible;
  const _LoadingCover({required this.visible});

  @override
  State<_LoadingCover> createState() => _LoadingCoverState();
}

class _LoadingCoverState extends State<_LoadingCover> {
  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return AnimatedOpacity(
      opacity: widget.visible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: ColoredBox(color: bg, child: const SizedBox.expand()),
      ),
    );
  }
}
