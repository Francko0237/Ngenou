import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/defis_provider.dart';
import '../../core/providers/locale_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/providers/projets_provider.dart';
import '../../core/providers/schedule_provider.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../social/notifications_page.dart';
import '../social/public_profile_page.dart';
import 'tabs/communaute_tab.dart';
import 'tabs/cours_tab.dart';
import 'tabs/decouvrir_tab.dart';
import 'tabs/quotidien_tab.dart';
import 'widgets/app_bottom_nav.dart';
import 'widgets/app_sidebar_nav.dart';

class AccueilPage extends StatefulWidget {
  const AccueilPage({super.key});

  @override
  State<AccueilPage> createState() => _AccueilPageState();
}

class _AccueilPageState extends State<AccueilPage> {
  int _navIndex = 0;
  int _selectedSubTab = 0;
  String _username = 'Ami';
  String _userRole = 'student';
  bool _wasSyncing = false;

  // ── Clés globales pour le tutoriel Dashboard (onglet Cours) ─────────────
  final _keyTutorialBtn = GlobalKey();
  final _keyCourseToggle = GlobalKey();
  final _keyFab = GlobalKey();
  final _keyBottomBar = GlobalKey();
  final _keySettings = GlobalKey();
  final _keyThemeToggle = GlobalKey();

  // ── Clés pour le tutoriel Découvrir (onglet index 0) ─────────────────────
  final _keyDecouvrirOptions = GlobalKey();
  final _keyDecouvrirPublish = GlobalKey();

  // ── Clés pour le tutoriel Communauté (onglet index 1) ────────────────────
  final _keyCommunauteSegment = GlobalKey();

  // ── Clés pour le tutoriel Quotidien (onglet index 3) ─────────────────────
  final _keyDefiHero = GlobalKey();
  final _keyTachesSection = GlobalKey();
  final _keyPlanningSection = GlobalKey();

  bool _showDecouvrirTutorial = false;
  bool _showCommunauteTutorial = false;
  bool _showTutorial = false;
  bool _showQuotidienTutorial = false;
  int _unreadNotifs = 0;
  final ValueNotifier<int> _composerSignal = ValueNotifier<int>(0);

  List<AppBottomNavItem> _buildNavItems(BuildContext context) => [
        AppBottomNavItem(
          label: context.t('nav.discover'),
          icon: Icons.explore_outlined,
          activeIcon: Icons.explore_rounded,
        ),
        AppBottomNavItem(
          label: context.t('nav.community'),
          icon: Icons.groups_outlined,
          activeIcon: Icons.groups_rounded,
        ),
        AppBottomNavItem(
          label: context.t('nav.courses'),
          icon: Icons.auto_stories_outlined,
          activeIcon: Icons.auto_stories_rounded,
        ),
        AppBottomNavItem(
          label: context.t('nav.daily'),
          icon: Icons.calendar_today_outlined,
          activeIcon: Icons.calendar_month_rounded,
        ),
      ];

  @override
  void initState() {
    super.initState();
    _loadUsername();
    SyncService.instance.addListener(_onSyncChanged);
    AuthService.authStateChanges.listen((_) {
      if (mounted) _loadUsername();
    });
    _wasSyncing = SyncService.instance.isSyncing;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (SyncService.instance.isSyncing) return;
      _refreshAllDataQuietly();
      // Démarrer le bon tuto selon l'onglet actif
      await _checkCurrentTabTutorial();
      if (mounted) {
        AppUpdateService.checkOnStartup(context);
      }
    });
  }

  Future<void> _checkCurrentTabTutorial() async {
    if (_navIndex == 0) {
      final should = await TutorialService.shouldShow('decouvrir_tab');
      if (should && mounted) setState(() => _showDecouvrirTutorial = true);
    } else if (_navIndex == 1) {
      final should = await TutorialService.shouldShow('communaute_tab');
      if (should && mounted) setState(() => _showCommunauteTutorial = true);
    } else if (_navIndex == 2) {
      final should = await TutorialService.shouldShow();
      if (should && mounted) setState(() => _showTutorial = true);
    } else if (_navIndex == 3) {
      final should = await TutorialService.shouldShow('quotidien_tab');
      if (should && mounted) setState(() => _showQuotidienTutorial = true);
    }
  }


  @override
  void dispose() {
    _composerSignal.dispose();
    SyncService.instance.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    final isSyncing = SyncService.instance.isSyncing;
    if (_wasSyncing && !isSyncing && mounted) _refreshAllDataQuietly();
    _wasSyncing = isSyncing;
  }

  Future<void> _loadUnreadNotifs() async {
    final count = await SocialNotificationsService.fetchUnreadCount();
    if (mounted) setState(() => _unreadNotifs = count);
  }

  Future<void> _refreshAllDataQuietly() async {
    if (!mounted) return;
    try {
      await _loadUsername();
      await _loadUnreadNotifs();
      if (!mounted) return;
      await TeacherCoursesService.syncPublicCourseIds();
      if (!mounted) return;
      await context.read<CustomCoursesProvider>().loadCustomCourses();
      if (!mounted) return;
      await context.read<ProjetsProvider>().loadProjets();
      if (!mounted) return;
      await context.read<ScheduleProvider>().load();
      if (mounted) context.read<ScheduleProvider>().rescheduleAllTasks();
      if (!mounted) return;
      await context.read<ProgressionProvider>().loadAllProgressions();
      if (!mounted) return;
      await context.read<DefisProvider>().loadTodaySession();
    } catch (e) {
      debugPrint('Erreur refreshAllDataQuietly : $e');
    }
  }

  Future<void> _loadUsername() async {
    final name = await AuthService.getUsername();
    final role = await AuthService.getUserRole();
    if (mounted && (name != _username || role != _userRole)) {
      setState(() {
        _username = name;
        _userRole = role;
      });
    }
  }

  /// Bouton ampoule — relance le tutoriel de l'onglet actif
  void _startTutorial() {
    switch (_navIndex) {
      case 0:
        TutorialService.reset('decouvrir_tab').then((_) {
          if (mounted) setState(() => _showDecouvrirTutorial = true);
        });
      case 1:
        TutorialService.reset('communaute_tab').then((_) {
          if (mounted) setState(() => _showCommunauteTutorial = true);
        });
      case 2:
        TutorialService.reset('dashboard').then((_) {
          if (mounted) setState(() => _showTutorial = true);
        });
      case 3:
        TutorialService.reset('quotidien_tab').then((_) {
          if (mounted) setState(() => _showQuotidienTutorial = true);
        });
    }
  }

  // ── Gestion du changement d'onglet avec déclenchement du bon tutoriel ────
  Future<void> _onTabChanged(int idx) async {
    setState(() => _navIndex = idx);
    if (idx == 0) {
      final should = await TutorialService.shouldShow('decouvrir_tab');
      if (should && mounted) setState(() => _showDecouvrirTutorial = true);
    } else if (idx == 1) {
      final should = await TutorialService.shouldShow('communaute_tab');
      if (should && mounted) setState(() => _showCommunauteTutorial = true);
    } else if (idx == 2) {
      final should = await TutorialService.shouldShow();
      if (should && mounted) setState(() => _showTutorial = true);
    } else if (idx == 3) {
      final should = await TutorialService.shouldShow('quotidien_tab');
      if (should && mounted) setState(() => _showQuotidienTutorial = true);
    }
  }

  List<TutorialStep> _buildSteps() => [
    TutorialStep(
      targetKey: _keyCourseToggle,
      category: 'APPRENTISSAGE',
      icon: Icons.auto_stories_rounded,
      title: 'Explorez vos matières',
      description:
          'Retrouvez tous vos cours interactifs par matière, vos leçons synthétisées et vos exercices. Basculez en un clic vers vos projets.',
      highlights: ['Maths, Algorithme, Ordinateurs...', 'Mode hors-ligne disponible'],
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    TutorialStep(
      targetKey: _keyFab,
      category: 'INTELLIGENCE ARTIFICIELLE',
      icon: Icons.psychology_rounded,
      title: 'Votre Tuteur Ngenou IA',
      description:
          'Une question sur une notion ou un exercice ? Votre tuteur personnel est disponible 24h/24 pour vous guider et vous expliquer pas à pas.',
      highlights: ['Explications sur mesure', 'Assistance continue'],
      spotShape: SpotShape.roundedRect,
      spotRadius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    TutorialStep(
      targetKey: _keyBottomBar,
      customTargetBuilder: (screen) {
        final box = _keyBottomBar.currentContext?.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize && box.attached) {
          final pos = box.localToGlobal(Offset.zero);
          return Rect.fromLTWH(
            pos.dx + box.size.width * 0.33,
            pos.dy + 4,
            box.size.width * 0.65,
            box.size.height - 8,
          );
        }
        return Rect.fromLTWH(
          screen.width * 0.33,
          screen.height - 76,
          screen.width * 0.65,
          64,
        );
      },
      category: 'PRATIQUE QUOTIDIENNE',
      icon: Icons.local_fire_department_rounded,
      title: 'Quotidien & Explorer',
      description:
          'Entraînez-vous chaque jour avec des défis rapides générés par l\'IA pour consolider vos acquis, et découvrez les cours partagés par la communauté.',
      highlights: ['Défis quotidiens', 'Partages communautaires'],
      spotShape: SpotShape.roundedRect,
      spotRadius: 16,
    ),
    TutorialStep(
      targetKey: _keyThemeToggle,
      targetKey2: _keySettings,
      category: 'PERSONNALISATION',
      icon: Icons.palette_outlined,
      title: 'Thème & Réglages',
      description:
          'Basculez à tout moment entre le mode clair et le mode sombre, et gérez votre profil ou vos données d\'apprentissage dans les paramètres.',
      highlights: ['Mode clair / sombre', 'Profil & synchronisation'],
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
    ),
    TutorialStep(
      targetKey: _keyTutorialBtn,
      category: 'AIDE RAPIDE',
      icon: Icons.lightbulb_outline_rounded,
      title: 'Guide toujours disponible',
      description:
          'Ce bouton ampoule vous permet de revoir ce guide à tout moment. Vous avez toutes les clés en main pour réussir avec Ngenou !',
      highlights: ['Toujours à portée de main', 'Bonne rentrée ! 🎉'],
      spotShape: SpotShape.roundedRect,
      spotRadius: 12,
      padding: const EdgeInsets.all(4),
    ),
  ];

  List<TutorialStep> _buildQuotidienSteps() => [
    TutorialStep(
      targetKey: _keyDefiHero,
      spotShape: SpotShape.roundedRect,
      spotRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      category: 'DÉFI DU JOUR',
      icon: Icons.local_fire_department_rounded,
      title: 'Ton défi du jour',
      description:
          "Chaque jour, l'IA génère une série de défis personnalisés. Appuie sur cette carte pour lancer ta session et gagner des XP.",
      highlights: ['+20 XP par session', 'QCM + algo', 'Nouveau chaque jour'],
    ),
    TutorialStep(
      targetKey: _keyTachesSection,
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      category: 'TÂCHES',
      icon: Icons.checklist_rounded,
      title: "Tâches d'aujourd'hui",
      description:
          "Retrouve ici un aperçu de tes tâches du jour. Appuie sur \u00ab\u00a0Tout voir\u00a0\u00bb pour les gérer en détail ou ajouter une nouvelle tâche.",
      highlights: ['Ajouter une tâche', 'Voir toutes les tâches'],
    ),
    TutorialStep(
      targetKey: _keyPlanningSection,
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      category: 'PLANNING',
      icon: Icons.calendar_month_rounded,
      title: 'Emploi du temps IA',
      description:
          "Gère tes créneaux de révision et ton emploi du temps. L'IA peut générer un planning adapté à tes matières et à ta disponibilité.",
      highlights: ['Planning hebdomadaire', 'Rappels automatiques'],
    ),
  ];

  List<TutorialStep> _buildDecouvrirSteps() => [
    TutorialStep(
      targetKey: _keyDecouvrirPublish,
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
      category: 'PARTAGER',
      icon: Icons.edit_rounded,
      title: 'Partage tes idées et questions',
      description:
          'Publie une découverte, une question de cours ou un projet. Choisis l\'audience (Public, Amis ou Privé) en toute liberté.',
      highlights: ['Questions & Entraide', 'Extraits algo testables'],
    ),
    TutorialStep(
      targetKey: _keyDecouvrirOptions,
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
      category: 'CONTRÔLE DU FIL',
      icon: Icons.tune_rounded,
      title: 'Garde la main sur ton fil',
      description:
          'Active le mode Économie de data, le Mode Focus pendant les examens, ou réaffiche les thèmes et posts masqués.',
      highlights: ['Économie de data', 'Mode Focus'],
    ),
    TutorialStep(
      targetKey: _keyFab,
      spotShape: SpotShape.roundedRect,
      spotRadius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      category: 'TUTEUR IA',
      icon: Icons.psychology_rounded,
      title: 'Demande à Ngenou IA',
      description:
          'Sur chaque publication, clique sur le cerveau IA pour poser une question directement avec l\'aperçu du texte.',
      highlights: ['Réponse contextualisée'],
    ),
  ];

  List<TutorialStep> _buildCommunauteSteps() => [
    TutorialStep(
      targetKey: _keyCommunauteSegment,
      spotShape: SpotShape.roundedRect,
      spotRadius: 16,
      padding: const EdgeInsets.all(6),
      category: 'COMMUNAUTÉ',
      icon: Icons.groups_rounded,
      title: 'Groupes, Amis & Mon Jardin',
      description:
          'Retrouve ici tes groupes (avec tchat temps réel et tâches de projet), tes demandes d\'amis, et tes publications enregistrées hors-ligne.',
      highlights: ['Tchat de groupe', 'Amis & Abonnements', 'Enregistrés hors-ligne'],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final c = context.colors;
    final isDesktop = context.isDesktop;
    final isCompactSidebar = !context.isLargeDesktop;
    final showRightPanel = context.isLargeDesktop;
    final hideFab = isDesktop && _navIndex == 0 && showRightPanel;

    final actionButtons = <Widget>[
      IconButton(
        tooltip: 'Notifications sociales',
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationsPage()),
          ).then((_) => _loadUnreadNotifs());
        },
        icon: Badge(
          isLabelVisible: _unreadNotifs > 0,
          backgroundColor: scheme.primary,
          textColor: scheme.onPrimary,
          label: Text('$_unreadNotifs'),
          child: const Icon(Icons.notifications_outlined, size: 21),
        ),
      ),
      const SizedBox(width: 4),
      TutorialLightbulbButton(
        buttonKey: _keyTutorialBtn,
        tooltip: 'Guide de bienvenue',
        onTap: _startTutorial,
      ),
      const SizedBox(width: 4),
      IconButton(
        key: _keyThemeToggle,
        tooltip: 'Thème clair / sombre',
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
        icon: Icon(
          isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          size: 21,
        ),
        onPressed: () =>
            themeProvider.toggleTheme(isDark ? ThemeMode.light : ThemeMode.dark),
      ),
      const SizedBox(width: 4),
      IconButton(
        key: _keySettings,
        tooltip: 'Paramètres du compte',
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.settings_rounded, size: 21),
        onPressed: () =>
            context.push('/parametres').then((_) => _loadUsername()),
      ),
      const SizedBox(width: 8),
    ];

    final tabsBody = IndexedStack(
      index: _navIndex,
      children: [
        DecouvrirTab(
          username: _username,
          onExploreCourses: () => _onTabChanged(2),
          onOpenQuotidien: () => _onTabChanged(3),
          composerSignal: _composerSignal,
          optionsKey: _keyDecouvrirOptions,
          publishKey: isDesktop ? null : _keyDecouvrirPublish,
        ),
        CommunauteTab(segmentedKey: _keyCommunauteSegment),
        CoursTab(
          username: _username,
          userRole: _userRole,
          selectedSubTab: _selectedSubTab,
          onSubTabChanged: (val) => setState(() => _selectedSubTab = val),
          onRefresh: _refreshAllDataQuietly,
          toggleKey: _keyCourseToggle,
        ),
        QuotidienTab(
          defiHeroKey: _keyDefiHero,
          tachesSectionKey: _keyTachesSection,
          planningSectionKey: _keyPlanningSection,
        ),
      ],
    );

    final aiFab = FloatingActionButton.extended(
      key: _keyFab,
      heroTag: 'ngenou_ai_fab',
      onPressed: () => context.push('/ngenou-chat'),
      backgroundColor: isDark ? const Color(0xFF1E1E28) : Colors.white,
      elevation: 3,
      highlightElevation: 5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(
          color: isDark ? Colors.white12 : Colors.black12,
          width: 1,
        ),
      ),
      icon: Image.asset(
        'assets/images/launcher_icon.png',
        height: 28,
        width: 28,
      ),
      label: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [Color(0xFF3498DB), Color(0xFFF1C40F)],
        ).createShader(bounds),
        child: const Text(
          'Ngenou IA',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 13.5,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );

    return Focus(
      autofocus: false,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.keyN &&
            _navIndex == 0 &&
            FocusManager.instance.primaryFocus?.context?.widget
                is! EditableText) {
          _composerSignal.value++;
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            appBar: isDesktop
                ? null
                : AppBar(
                    title: Row(
                      children: [
                        Image.asset(
                          'assets/images/logo.png',
                          height: 38,
                          width: 38,
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Ngenou',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            fontSize: 20,
                          ),
                        ),
                      ],
                    ),
                    elevation: 0,
                    backgroundColor: Colors.transparent,
                    actions: actionButtons,
                  ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            floatingActionButton: hideFab ? null : aiFab,
            body: isDesktop
                ? Row(
                    children: [
                      AppSidebarNav(
                        key: _keyBottomBar,
                        compact: isCompactSidebar,
                        selectedIndex: _navIndex,
                        onDestinationSelected: _onTabChanged,
                        items: _buildNavItems(context),
                        username: _username,
                        publishKey: _keyDecouvrirPublish,
                        onPublish: () {
                          if (_navIndex != 0) _onTabChanged(0);
                          _composerSignal.value++;
                        },
                        onOpenProfile: () {
                          final uid = AuthService.currentUser?.id;
                          if (uid == null) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PublicProfilePage(
                                userId: uid,
                                initialName: _username,
                              ),
                            ),
                          );
                        },
                        onOpenSettings: () => context
                            .push('/parametres')
                            .then((_) => _loadUsername()),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            // Barre d'en-tête desktop fine sans doublon de logo
                            Container(
                              height: 56,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).scaffoldBackgroundColor,
                                border: Border(
                                  bottom: BorderSide(color: c.border),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Spacer(),
                                  ...actionButtons,
                                ],
                              ),
                            ),
                            Expanded(child: tabsBody),
                          ],
                        ),
                      ),
                    ],
                  )
                : tabsBody,
            bottomNavigationBar: isDesktop
                ? null
                : AppBottomNav(
                    key: _keyBottomBar,
                    selectedIndex: _navIndex,
                    onDestinationSelected: _onTabChanged,
                    items: _buildNavItems(context),
                  ),
          ),

        // ── Overlay tutoriel Découvrir ────────────────────────────────────
        if (_showDecouvrirTutorial && _navIndex == 0)
          TutorialOverlay(
            tutorialId: 'decouvrir_tab',
            steps: _buildDecouvrirSteps(),
            onDone: () => setState(() => _showDecouvrirTutorial = false),
          ),

        // ── Overlay tutoriel Communauté ───────────────────────────────────
        if (_showCommunauteTutorial && _navIndex == 1)
          TutorialOverlay(
            tutorialId: 'communaute_tab',
            steps: _buildCommunauteSteps(),
            onDone: () => setState(() => _showCommunauteTutorial = false),
          ),

        // ── Overlay tutoriel Dashboard (onglet Cours) ────────────────────
        if (_showTutorial && _navIndex == 2)
          TutorialOverlay(
            tutorialId: 'dashboard',
            steps: _buildSteps(),
            onDone: () => setState(() => _showTutorial = false),
          ),

        // ── Overlay tutoriel Quotidien ────────────────────────────────────
        if (_showQuotidienTutorial && _navIndex == 3)
          TutorialOverlay(
            tutorialId: 'quotidien_tab',
            steps: _buildQuotidienSteps(),
            onDone: () => setState(() => _showQuotidienTutorial = false),
          ),
      ],
    ),
    );
  }
}
