import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/defis_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/providers/projets_provider.dart';
import '../../core/providers/schedule_provider.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/services/admin_dashboard_service.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/social_unread_service.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../admin/admin_command_center_page.dart';
import '../enseignant/enseignant_dashboard_page.dart';
import '../parent/parent_dashboard_page.dart';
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
  String? _avatarUrl = AuthService.cachedAvatarUrl;
  bool? _sidebarCompactOverride;

  // ── Clés globales pour le tutoriel Dashboard (onglet Cours) ─────────────
  final _keyTutorialBtn = GlobalKey();
  final _keyCourseFolderSearch = GlobalKey();
  final _keyCourseToggle = GlobalKey();
  final _keyFab = GlobalKey();
  final _keyBottomBar = GlobalKey();
  final _keySettings = GlobalKey();
  final _keyThemeToggle = GlobalKey();

  // ── Clés pour le tutoriel Découvrir (onglet index 0) ─────────────────────
  final _keyDecouvrirOptions = GlobalKey();
  final _keyDecouvrirPublish = GlobalKey();
  final _keyDecouvrirAiCard = GlobalKey();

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
  int _adminPendingAlerts = 0;
  final ValueNotifier<int> _composerSignal = ValueNotifier<int>(0);

  List<AppBottomNavItem> _buildNavItems(BuildContext context) {
    final isDesktop = context.isDesktop;
    if (_userRole == 'parent') {
      return [
        AppBottomNavItem(
          label: context.t('parent.nav_children'),
          icon: Icons.family_restroom_outlined,
          activeIcon: Icons.family_restroom_rounded,
        ),
        AppBottomNavItem(
          label: context.t('nav.notifications'),
          icon: Icons.notifications_outlined,
          activeIcon: Icons.notifications_rounded,
          badgeCount: _unreadNotifs,
        ),
      ];
    }

    final communityBadge =
        context.watch<SocialUnreadService>().totalCommunityBadge;
    return [
      AppBottomNavItem(
        label: context.t('nav.discover'),
        icon: Icons.explore_outlined,
        activeIcon: Icons.explore_rounded,
      ),
      AppBottomNavItem(
        label: context.t('nav.community'),
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
        badgeCount: communityBadge,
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
      if (_userRole == 'teacher' || (_userRole == 'admin' && isDesktop))
        AppBottomNavItem(
          label: context.t('nav.teacher'),
          icon: Icons.co_present_outlined,
          activeIcon: Icons.co_present_rounded,
        ),
      if (_userRole == 'admin')
        AppBottomNavItem(
          label: context.t('nav.admin'),
          icon: Icons.shield_outlined,
          activeIcon: Icons.admin_panel_settings_rounded,
          badgeCount: _adminPendingAlerts,
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _loadUsername();
    SyncService.instance.addListener(_onSyncChanged);
    AppFlowService.overlaysBlockingNotifier.addListener(
      _onOverlaysBlockingChanged,
    );
    AuthService.authStateChanges.listen((_) {
      if (mounted) _loadUsername();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (SyncService.instance.isSyncing) return;
      _refreshAllDataQuietly();
      // Démarrer le bon tuto selon l'onglet actif seulement si aucun overlay ne bloque
      if (!AppFlowService.overlaysBlockingNotifier.value) {
        await _checkCurrentTabTutorial();
      }
      if (mounted) {
        AppUpdateService.checkOnStartup(context);
      }
    });
  }

  Future<void> _onOverlaysBlockingChanged() async {
    if (!mounted || AppFlowService.overlaysBlockingNotifier.value) return;
    _refreshAllDataQuietly();
    AppFlowService.notifySocialDataChanged();
    _loadUnreadNotifs(forceRefresh: true);
    final welcomeBack = AppFlowService.consumePendingWelcomeBack();
    if (welcomeBack != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tRead('auth.welcome_back_toast', {'name': welcomeBack}),
          ),
          backgroundColor: context.colors.primary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
        ),
      );
      return;
    }
    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted && !AppFlowService.overlaysBlockingNotifier.value) {
      await _checkCurrentTabTutorial();
    }
  }

  Future<void> _checkCurrentTabTutorial() async {
    if (_userRole == 'parent') return;
    if (AppFlowService.overlaysBlockingNotifier.value) return;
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
    AppFlowService.overlaysBlockingNotifier.removeListener(
      _onOverlaysBlockingChanged,
    );
    SyncService.instance.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    if (!SyncService.instance.isSyncing && mounted) {
      _refreshAllDataQuietly();
    }
  }

  Future<void> _loadUnreadNotifs({bool forceRefresh = false}) async {
    final count = await SocialNotificationsService.fetchUnreadCount(
      forceRefresh: forceRefresh,
    );
    int adminAlerts = 0;
    if (_userRole == 'admin') {
      adminAlerts = await AdminDashboardService.fetchAlertBadgeCount(
        forceRefresh: forceRefresh,
      );
    }
    if (mounted) {
      setState(() {
        _unreadNotifs = count;
        _adminPendingAlerts = adminAlerts;
      });
    }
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
    String? resolvedAvatar = AuthService.cachedAvatarUrl;

    try {
      final publicFields = await SocialProfileService.getMyPublicFields();
      final dbUrl = publicFields['avatar_url'] as String?;
      final trimmedDb = dbUrl?.trim();
      if (trimmedDb != null && trimmedDb.isNotEmpty) {
        resolvedAvatar = trimmedDb;
        await AuthService.cacheAvatarUrl(trimmedDb);
      } else {
        resolvedAvatar = AuthService.googleAvatarUrl;
        await AuthService.cacheAvatarUrl(null);
      }
    } catch (_) {}

    if (mounted &&
        (name != _username || role != _userRole || resolvedAvatar != _avatarUrl)) {
      final roleChanged = role != _userRole;
      setState(() {
        _username = name;
        _userRole = role;
        _avatarUrl = resolvedAvatar;
        if (roleChanged) _navIndex = 0;
      });
    }
    if (AuthService.isAuthenticated && mounted) {
      final onboarded = await AuthService.isOnboardingCompleted();
      if (!onboarded && mounted) {
        context.go('/account-setup');
      }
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
    if (idx == _navIndex) {
      if (context.isDesktop) {
        final currentCompact =
            _sidebarCompactOverride ?? !context.isLargeDesktop;
        setState(() => _sidebarCompactOverride = !currentCompact);
      }
      return;
    }
    setState(() => _navIndex = idx);
    if (idx == 1) {
      AppFlowService.notifySocialDataChanged();
    }
    if (AppFlowService.overlaysBlockingNotifier.value) return;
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
      targetKey: _keyCourseFolderSearch,
      category: context.tRead('tutorials.dash_cat_folders'),
      icon: Icons.create_new_folder_outlined,
      title: context.tRead('tutorials.dash_title_folders'),
      description: context.tRead('tutorials.dash_desc_folders'),
      highlights: context.tRead('tutorials.dash_hl_folders').split('|'),
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.all(6),
    ),
    TutorialStep(
      targetKey: _keyCourseToggle,
      category: context.tRead('tutorials.dash_cat_learn'),
      icon: Icons.auto_stories_rounded,
      title: context.tRead('tutorials.dash_title_learn'),
      description: context.tRead('tutorials.dash_desc_learn'),
      highlights: context.tRead('tutorials.dash_hl_learn').split('|'),
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    TutorialStep(
      targetKey: _keyFab,
      category: context.tRead('tutorials.dash_cat_ai'),
      icon: Icons.psychology_rounded,
      title: context.tRead('tutorials.dash_title_ai'),
      description: context.tRead('tutorials.dash_desc_ai'),
      highlights: context.tRead('tutorials.dash_hl_ai').split('|'),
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
          if (box.size.height > box.size.width) {
            // Barre latérale Desktop (AppSidebarNav)
            return Rect.fromLTWH(
              pos.dx + 4,
              pos.dy + 4,
              box.size.width - 8,
              box.size.height - 8,
            );
          }
          // Barre de navigation inférieure Mobile (AppBottomNav)
          return Rect.fromLTWH(
            pos.dx + 6,
            pos.dy + 4,
            box.size.width - 12,
            box.size.height - 8,
          );
        }
        return Rect.fromLTWH(6, screen.height - 76, screen.width - 12, 64);
      },
      category: context.tRead('tutorials.dash_cat_daily'),
      icon: Icons.explore_rounded,
      title: context.tRead('tutorials.dash_title_daily'),
      description: context.tRead('tutorials.dash_desc_daily'),
      highlights: context.tRead('tutorials.dash_hl_daily').split('|'),
      spotShape: SpotShape.roundedRect,
      spotRadius: 16,
    ),
    TutorialStep(
      targetKey: _keyThemeToggle,
      targetKey2: _keySettings,
      category: context.tRead('tutorials.dash_cat_theme'),
      icon: Icons.palette_outlined,
      title: context.tRead('tutorials.dash_title_theme'),
      description: context.tRead('tutorials.dash_desc_theme'),
      highlights: context.tRead('tutorials.dash_hl_theme').split('|'),
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
    ),
    TutorialStep(
      targetKey: _keyTutorialBtn,
      category: context.tRead('tutorials.dash_cat_help'),
      icon: Icons.lightbulb_outline_rounded,
      title: context.tRead('tutorials.dash_title_help'),
      description: context.tRead('tutorials.dash_desc_help'),
      highlights: context.tRead('tutorials.dash_hl_help').split('|'),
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
      category: context.tRead('tutorials.quot_cat_defi'),
      icon: Icons.local_fire_department_rounded,
      title: context.tRead('tutorials.quot_title_defi'),
      description: context.tRead('tutorials.quot_desc_defi'),
      highlights: context.tRead('tutorials.quot_hl_defi').split('|'),
    ),
    TutorialStep(
      targetKey: _keyTachesSection,
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      category: context.tRead('tutorials.quot_cat_tasks'),
      icon: Icons.checklist_rounded,
      title: context.tRead('tutorials.quot_title_tasks'),
      description: context.tRead('tutorials.quot_desc_tasks'),
      highlights: context.tRead('tutorials.quot_hl_tasks').split('|'),
    ),
    TutorialStep(
      targetKey: _keyPlanningSection,
      spotShape: SpotShape.roundedRect,
      spotRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      category: context.tRead('tutorials.quot_cat_plan'),
      icon: Icons.calendar_month_rounded,
      title: context.tRead('tutorials.quot_title_plan'),
      description: context.tRead('tutorials.quot_desc_plan'),
      highlights: context.tRead('tutorials.quot_hl_plan').split('|'),
    ),
  ];

  List<TutorialStep> _buildDecouvrirSteps({required bool useRightPanelAiCard}) => [
    TutorialStep(
      targetKey: _keyDecouvrirPublish,
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
      category: context.tRead('tutorials.disc_cat_share'),
      icon: Icons.edit_rounded,
      title: context.tRead('tutorials.disc_title_share'),
      description: context.tRead('tutorials.disc_desc_share'),
      highlights: context.tRead('tutorials.disc_hl_share').split('|'),
    ),
    TutorialStep(
      targetKey: _keyDecouvrirOptions,
      spotShape: SpotShape.roundedRect,
      spotRadius: 14,
      padding: const EdgeInsets.all(6),
      category: context.tRead('tutorials.disc_cat_ctrl'),
      icon: Icons.tune_rounded,
      title: context.tRead('tutorials.disc_title_ctrl'),
      description: context.tRead('tutorials.disc_desc_ctrl'),
      highlights: context.tRead('tutorials.disc_hl_ctrl').split('|'),
    ),
    TutorialStep(
      targetKey: useRightPanelAiCard ? _keyDecouvrirAiCard : _keyFab,
      spotShape: SpotShape.roundedRect,
      spotRadius: useRightPanelAiCard ? 16 : 28,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      category: context.tRead('tutorials.disc_cat_ai'),
      icon: Icons.psychology_rounded,
      title: context.tRead('tutorials.disc_title_ai'),
      description: context.tRead('tutorials.disc_desc_ai'),
      highlights: context.tRead('tutorials.disc_hl_ai').split('|'),
    ),
  ];

  List<TutorialStep> _buildCommunauteSteps() => [
    TutorialStep(
      targetKey: _keyCommunauteSegment,
      spotShape: SpotShape.roundedRect,
      spotRadius: 16,
      padding: const EdgeInsets.all(6),
      category: context.tRead('tutorials.comm_cat'),
      icon: Icons.groups_rounded,
      title: context.tRead('tutorials.comm_title'),
      description: context.tRead('tutorials.comm_desc'),
      highlights: context.tRead('tutorials.comm_hl').split('|'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;
    final isDesktop = context.isDesktop;
    final isCompactSidebar = _sidebarCompactOverride ?? !context.isLargeDesktop;
    final showRightPanel = context.isLargeDesktop;
    final isParent = _userRole == 'parent';
    final isTeacher = _userRole == 'teacher';
    final isAdmin = _userRole == 'admin';
    final showTeacherTab = isTeacher || (isAdmin && isDesktop);

    final tabWidgets = isParent
        ? <Widget>[
            const ParentDashboardPage(embedded: true),
            const NotificationsPage(embedded: true),
          ]
        : <Widget>[
            DecouvrirTab(
              username: _username,
              avatarUrl: _avatarUrl,
              onExploreCourses: () => _onTabChanged(2),
              onOpenCommunity: () => _onTabChanged(1),
              onOpenQuotidien: () => _onTabChanged(3),
              composerSignal: _composerSignal,
              optionsKey: _keyDecouvrirOptions,
              publishKey: _keyDecouvrirPublish,
              aiCardKey: _keyDecouvrirAiCard,
            ),
            CommunauteTab(segmentedKey: _keyCommunauteSegment),
            CoursTab(
              username: _username,
              userRole: _userRole,
              selectedSubTab: _selectedSubTab,
              onSubTabChanged: (val) => setState(() => _selectedSubTab = val),
              onRefresh: _refreshAllDataQuietly,
              toggleKey: _keyCourseToggle,
              folderSearchKey: _keyCourseFolderSearch,
            ),
            QuotidienTab(
              defiHeroKey: _keyDefiHero,
              tachesSectionKey: _keyTachesSection,
              planningSectionKey: _keyPlanningSection,
            ),
            if (showTeacherTab) const EnseignantDashboardPage(embedded: true),
            if (isAdmin) const AdminCommandCenterPage(embedded: true),
          ];

    final effectiveNavIndex =
        _navIndex.clamp(0, tabWidgets.length - 1);
    final hideFab =
        isParent ||
        (isDesktop && effectiveNavIndex == 0 && showRightPanel) ||
        effectiveNavIndex >= 4;

    final actionButtons = <Widget>[
      IconButton(
        tooltip: context.t('nav.social_notifications'),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationsPage()),
          ).then((_) => _loadUnreadNotifs(forceRefresh: true));
        },
        icon: Badge(
          isLabelVisible: _unreadNotifs > 0,
          backgroundColor: context.colors.error,
          textColor: Colors.white,
          label: Text(_unreadNotifs > 99 ? '99+' : '$_unreadNotifs'),
          child: const Icon(Icons.notifications_outlined, size: 21),
        ),
      ),
      const SizedBox(width: 4),
      TutorialLightbulbButton(
        buttonKey: _keyTutorialBtn,
        tooltip: context.t('nav.welcome_guide'),
        onTap: _startTutorial,
      ),
      const SizedBox(width: 4),
      IconButton(
        key: _keyThemeToggle,
        tooltip: context.t('nav.theme_tooltip'),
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
        tooltip: context.t('nav.account_settings'),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.settings_rounded, size: 21),
        onPressed: () =>
            context.push('/parametres').then((_) => _loadUsername()),
      ),
      const SizedBox(width: 8),
    ];

    final tabsBody = IndexedStack(
      index: effectiveNavIndex,
      children: tabWidgets,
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
                        selectedIndex: effectiveNavIndex,
                        onDestinationSelected: _onTabChanged,
                        items: _buildNavItems(context),
                        username: _username,
                        avatarUrl: _avatarUrl,
                        onToggleCompact: () => setState(
                          () => _sidebarCompactOverride = !isCompactSidebar,
                        ),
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
                    selectedIndex: effectiveNavIndex,
                    onDestinationSelected: _onTabChanged,
                    items: _buildNavItems(context),
                  ),
          ),

        // ── Overlay tutoriel Découvrir ────────────────────────────────────
        if (_showDecouvrirTutorial && _navIndex == 0)
          TutorialOverlay(
            tutorialId: 'decouvrir_tab',
            steps: _buildDecouvrirSteps(useRightPanelAiCard: hideFab),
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
