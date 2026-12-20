import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/projet.dart';
import '../../../core/providers/custom_courses_provider.dart';
import '../../../core/providers/progression_provider.dart';
import '../../../core/providers/projets_provider.dart';
import '../../../core/providers/defis_provider.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_chip.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../modules/modules_registry.dart';
import '../widgets/matiere_card.dart';
import '../../projets/widgets/projet_card.dart';
import '../../projets/widgets/projet_context_menu.dart';
import '../../projets/create_project_wizard_page.dart';
import '../../projets/projet_detail_page.dart';

class CoursTab extends StatefulWidget {
  final String username;
  final String userRole;
  final int selectedSubTab; // 0 = Mes cours, 1 = Projets
  final ValueChanged<int> onSubTabChanged;
  final VoidCallback onRefresh;
  final GlobalKey? toggleKey;

  const CoursTab({
    super.key,
    required this.username,
    required this.userRole,
    required this.selectedSubTab,
    required this.onSubTabChanged,
    required this.onRefresh,
    this.toggleKey,
  });

  @override
  State<CoursTab> createState() => _CoursTabState();
}

class _CoursTabState extends State<CoursTab> {
  static const bool _showProjetsInUi = false;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.selectedSubTab);
  }

  @override
  void didUpdateWidget(CoursTab old) {
    super.didUpdateWidget(old);
    // Si le parent change l'onglet (tap sur le toggle), on anime le PageView
    if (old.selectedSubTab != widget.selectedSubTab) {
      _pageController.animateToPage(
        widget.selectedSubTab,
        duration: AppDurations.slow,
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final primary = c.primary;
    final progProvider = context.watch<ProgressionProvider>();
    final projetsProvider = context.watch<ProjetsProvider>();
    final customProvider = context.watch<CustomCoursesProvider>();
    final defisProvider = context.watch<DefisProvider>();

    // Calcul des cours affichés (natives + custom hors projets)
    final allCustomIds = customProvider.modules
        .map((m) => m.matiere.id)
        .toList();
    final inProjectIds = projetsProvider.projets
        .expand((p) => p.matiereIds)
        .toSet();
    final horsProjetIds = allCustomIds
        .where((id) => !inProjectIds.contains(id))
        .toSet();

    final matieres = ModulesRegistry.matieres.where((m) {
      if (!m.id.startsWith('custom_')) return true;
      return horsProjetIds.contains(m.id);
    }).toList();

    // Calcul des mini-stats
    double totalProg = 0;
    int evaluatedCount = 0;
    for (final m in matieres) {
      final p = progProvider.getProgressionGlobale(m.id);
      if (p > 0) {
        totalProg += p;
        evaluatedCount++;
      }
    }
    final avgProg = matieres.isNotEmpty && evaluatedCount > 0
        ? (totalProg / matieres.length).clamp(0.0, 100.0)
        : 0.0;
    final streak = defisProvider.history.length;

    if (context.isDesktop) {
      return _buildDesktopLayout(
        context: context,
        matieres: matieres,
        progProvider: progProvider,
        projetsProvider: projetsProvider,
        avgProg: avgProg,
        streak: streak,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final hPad = w > AppBreakpoints.largeDesktop
            ? w * 0.08
            : w > AppBreakpoints.feedMaxWidth
            ? w * 0.05
            : 18.0;
        final cols = w > 1100
            ? 4
            : w > 700
            ? 3
            : 2;
        // Ratio ajusté pour coller au contenu de MatiereCard (cover 55% + texte 45%)
        // sans laisser d'espace blanc en bas
        final ratio = w > 900 ? 1.15 : 0.95;

        return Column(
          children: [
            // ─── Partie fixe : salutation + stats + toggle ─────────────────
            SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Salutation
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('courses.greeting', {'name': widget.username}),
                                style: context.text.headlineMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.t('courses.ready_sub'),
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (widget.userRole == 'teacher' ||
                            widget.userRole == 'admin')
                          GestureDetector(
                            onTap: () => context
                                .push('/enseignant')
                                .then((_) => widget.onRefresh()),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.chip,
                                ),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.3),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.co_present_rounded,
                                    size: 16,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.t('courses.teacher_space'),
                                    style: context.text.labelSmall?.copyWith(
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Mini-Stats Bar
                    Row(
                      children: [
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.menu_book_rounded,
                            iconColor: c.info,
                            value: '${matieres.length}',
                            label: context.t('courses.subjects'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.check_circle_rounded,
                            iconColor: c.success,
                            value: '${avgProg.toStringAsFixed(0)}%',
                            label: context.t('courses.mastered'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMiniStatCard(
                            context: context,
                            icon: Icons.local_fire_department_rounded,
                            iconColor: c.warning,
                            value: streak > 0 ? context.t('courses.streak_days', {'count': '$streak'}) : context.t('courses.streak_active'),
                            label: context.t('courses.streak'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Accès allégé : Catalogue + Menu Outils & Bilan
                    Row(
                      key: _showProjetsInUi ? null : widget.toggleKey,
                      children: [
                        Expanded(
                          child: _quickToolChip(
                            context: context,
                            icon: Icons.public_rounded,
                            label: context.t('courses.public_catalog'),
                            color: c.info,
                            onTap: () => context.push('/catalogue'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _quickToolChip(
                            context: context,
                            icon: Icons.apps_rounded,
                            label: context.t('courses.tools_and_report'),
                            color: primary,
                            onTap: () => _openToolsSheet(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_showProjetsInUi) ...[
                      // Toggle Mes cours / Projets
                      Center(
                        child: Container(
                          key: widget.toggleKey,
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 440),
                          decoration: BoxDecoration(
                            color: c.subtleSurface,
                            borderRadius: BorderRadius.circular(
                              AppRadius.bubble,
                            ),
                          ),
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          child: LayoutBuilder(
                            builder: (context, boxConstraints) {
                              final indicatorWidth =
                                  boxConstraints.maxWidth / 2;
                              return Stack(
                                children: [
                                  AnimatedPositioned(
                                    duration: AppDurations.slow,
                                    curve: Curves.easeOutCubic,
                                    left: widget.selectedSubTab == 0
                                        ? 0
                                        : indicatorWidth,
                                    top: 0,
                                    bottom: 0,
                                    width: indicatorWidth,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: c.elevatedSurface,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.chip,
                                        ),
                                        boxShadow: AppShadows.cardLight(),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _SubTabButton(
                                          label: context.t('courses.my_courses_tab'),
                                          icon: Icons.auto_stories_rounded,
                                          selected: widget.selectedSubTab == 0,
                                          onTap: () =>
                                              widget.onSubTabChanged(0),
                                        ),
                                      ),
                                      Expanded(
                                        child: _SubTabButton(
                                          label: context.t('courses.projects_tab'),
                                          icon: Icons.folder_special_rounded,
                                          selected: widget.selectedSubTab == 1,
                                          onTap: () =>
                                              widget.onSubTabChanged(1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ],
                ),
              ),
            ),

            // ─── Contenu principal ──────────────────────────────────────────
            Expanded(
              child: _showProjetsInUi
                  ? PageView(
                      controller: _pageController,
                      physics: const ClampingScrollPhysics(),
                      onPageChanged: (index) {
                        widget.onSubTabChanged(index);
                      },
                      children: [
                        _CoursPage(
                          matieres: matieres,
                          progProvider: progProvider,
                          hPad: hPad,
                          cols: cols,
                          ratio: ratio,
                        ),
                        _ProjetsPage(
                          projetsProvider: projetsProvider,
                          progProvider: progProvider,
                          hPad: hPad,
                          onRefresh: widget.onRefresh,
                        ),
                      ],
                    )
                  : _CoursPage(
                      matieres: matieres,
                      progProvider: progProvider,
                      hPad: hPad,
                      cols: cols,
                      ratio: ratio,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopLayout({
    required BuildContext context,
    required List<dynamic> matieres,
    required ProgressionProvider progProvider,
    required ProjetsProvider projetsProvider,
    required double avgProg,
    required int streak,
  }) {
    final c = context.colors;
    final primary = c.primary;
    final showSidePanel = context.isLargeDesktop;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Colonne principale centrée : En-tête + Grille des cours ───────────
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('courses.greeting', {'name': widget.username}),
                                style: context.text.headlineMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.t('courses.ready_sub'),
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (!showSidePanel) ...[
                          _quickToolChip(
                            context: context,
                            icon: Icons.public_rounded,
                            label: context.t('courses.catalog_short'),
                            color: c.info,
                            onTap: () => context.push('/catalogue'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _quickToolChip(
                            context: context,
                            icon: Icons.apps_rounded,
                            label: context.t('courses.tools_short'),
                            color: primary,
                            onTap: () => _openToolsSheet(context),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        if (widget.userRole == 'teacher' ||
                            widget.userRole == 'admin')
                          _quickToolChip(
                            context: context,
                            icon: Icons.co_present_rounded,
                            label: context.t('courses.teacher_space'),
                            color: primary,
                            onTap: () => context
                                .push('/enseignant')
                                .then((_) => widget.onRefresh()),
                          ),
                      ],
                    ),
                    if (!showSidePanel) ...[
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.menu_book_rounded,
                              iconColor: c.info,
                              value: '${matieres.length}',
                              label: context.t('courses.subjects'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.check_circle_rounded,
                              iconColor: c.success,
                              value: '${avgProg.toStringAsFixed(0)}%',
                              label: context.t('courses.mastered'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMiniStatCard(
                              context: context,
                              icon: Icons.local_fire_department_rounded,
                              iconColor: c.warning,
                              value: streak > 0
                                  ? context.t('courses.streak_days', {'count': '$streak'})
                                  : context.t('courses.streak_active'),
                              label: context.t('courses.active_streak'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Expanded(
                      child: _CoursPage(
                        matieres: matieres,
                        progProvider: progProvider,
                        hPad: 0,
                        cols: 3,
                        ratio: 1.02,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── Panneau latéral droit collé à droite (Desktop large >= 1280 px) ───
        if (showSidePanel) ...[
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                0,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('courses.overview'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm + 4),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.menu_book_rounded,
                          color: c.info,
                          label: context.t('courses.subjects_followed'),
                          value: '${matieres.length}',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.check_circle_rounded,
                          color: c.success,
                          label: context.t('courses.avg_progress'),
                          value: '${avgProg.toStringAsFixed(0)}%',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopStatRow(
                          context: context,
                          icon: Icons.local_fire_department_rounded,
                          color: c.warning,
                          label: context.t('courses.active_streak'),
                          value: streak > 0 ? context.t('courses.streak_days', {'count': '$streak'}) : context.t('courses.streak_active'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    key: _showProjetsInUi ? null : widget.toggleKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('courses.resources_tools'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.public_rounded,
                          color: c.info,
                          title: context.t('courses.public_catalog'),
                          subtitle: context.t('courses.public_catalog_sub'),
                          onTap: () => context.push('/catalogue'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.auto_awesome_rounded,
                          color: c.warning,
                          title: context.t('courses.ai_builder'),
                          subtitle: context.t('courses.ai_builder_sub'),
                          onTap: () => context.push('/course-builder'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.extension_rounded,
                          color: AppBrandPalette.aiAccent,
                          title: context.t('courses.extensions'),
                          subtitle: context.t('courses.extensions_sub'),
                          onTap: () => context.push('/extensions'),
                        ),
                        _desktopToolTile(
                          context: context,
                          icon: Icons.bar_chart_rounded,
                          color: primary,
                          title: context.t('courses.progress_report'),
                          subtitle: context.t('courses.progress_report_sub'),
                          onTap: () => context.push('/progression'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          Text(
            value,
            style: context.text.titleSmall?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _desktopToolTile({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        mouseCursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleSmall?.copyWith(fontSize: 13.5),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openToolsSheet(BuildContext context) {
    final c = context.colors;
    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: context.t('courses.resources_tools'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: c.warning,
                    size: 20,
                  ),
                ),
                title: Text(
                  context.t('courses.ai_builder'),
                  style: context.text.titleSmall,
                ),
                subtitle: Text(
                  context.t('courses.ai_builder_sheet_sub'),
                  style: context.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/course-builder');
                },
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppBrandPalette.aiAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: const Icon(
                    Icons.extension_rounded,
                    color: AppBrandPalette.aiAccent,
                    size: 20,
                  ),
                ),
                title: Text(
                  context.t('courses.extensions'),
                  style: context.text.titleSmall,
                ),
                subtitle: Text(
                  context.t('courses.extensions_sheet_sub'),
                  style: context.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/extensions');
                },
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.info.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(Icons.bar_chart_rounded, color: c.info, size: 20),
                ),
                title: Text(
                  context.t('courses.progress_report'),
                  style: context.text.titleSmall,
                ),
                subtitle: Text(
                  context.t('courses.progress_sheet_sub'),
                  style: context.text.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/progression');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickToolChip({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.chip),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 4,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: AppSpacing.xs + 2),
            Text(
              label,
              style: context.text.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStatCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: context.text.titleSmall?.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: context.text.bodySmall?.copyWith(fontSize: 10.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Page Mes cours ────────────────────────────────────────────────────────────

class _CoursPage extends StatelessWidget {
  final List<dynamic> matieres;
  final ProgressionProvider progProvider;
  final double hPad;
  final int cols;
  final double ratio;

  const _CoursPage({
    required this.matieres,
    required this.progProvider,
    required this.hPad,
    required this.cols,
    required this.ratio,
  });

  @override
  Widget build(BuildContext context) {
    final recent = progProvider.getMostRecentInProgressNotion();

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        if (recent != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
              child: _buildResumeCard(context, recent),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 80),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: ratio,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final matiere = matieres[index];
              final prog = progProvider.getProgressionGlobale(matiere.id);
              final isCustom = ModulesRegistry.isCustomMatiere(matiere.id);
              final isPublic = ModulesRegistry.isPublicCourse(matiere.id);
              return MatiereCard(
                titre: matiere.nom,
                icon: matiere.icone,
                isAvailable: matiere.isAvailable,
                progression: prog,
                isCustom: isCustom,
                isPublic: isPublic,
                matiereId: matiere.id,
                coverImageUrl: matiere.coverImageUrl,
                couleur: matiere.couleur,
                onTap: () => context.push('/cours/${matiere.id}'),
              );
            }, childCount: matieres.length),
          ),
        ),
      ],
    );
  }

  Widget _buildResumeCard(BuildContext context, Map<String, dynamic> recent) {
    final c = context.colors;
    final matiere = recent['matiere'];
    final notion = recent['notion'];

    return AppCard(
      padding: EdgeInsets.zero,
      highlightColor: c.primary,
      onTap: () => context.push('/cours/${matiere.id}/${notion.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Icon(
                Icons.play_circle_filled_rounded,
                color: c.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppBadge(
                        label: context.t('courses.in_progress').toUpperCase(),
                        tone: AppSemanticTone.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          matiere.nom,
                          style: context.text.bodySmall?.copyWith(
                            fontSize: 11,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notion.titre,
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppButton(
              label: context.t('courses.resume'),
              icon: Icons.arrow_forward_rounded,
              variant: AppButtonVariant.tonal,
              onPressed: () =>
                  context.push('/cours/${matiere.id}/${notion.id}'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Page Projets ──────────────────────────────────────────────────────────────

class _ProjetsPage extends StatelessWidget {
  final ProjetsProvider projetsProvider;
  final ProgressionProvider progProvider;
  final double hPad;
  final VoidCallback onRefresh;

  const _ProjetsPage({
    required this.projetsProvider,
    required this.progProvider,
    required this.hPad,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 80),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildCreateProjectCard(context),
        const SizedBox(height: 16),
        if (projetsProvider.projets.isEmpty)
          _buildEmptyProjetState(context)
        else
          ...projetsProvider.projets.asMap().entries.map((entry) {
            final i = entry.key;
            final projet = entry.value;
            final progression = projetsProvider.getProgressionProjet(
              projet,
              progProvider,
            );
            return Padding(
              padding: EdgeInsets.only(
                bottom: i < projetsProvider.projets.length - 1 ? 12 : 0,
              ),
              child: ProjetCard(
                projet: projet,
                progression: progression,
                onTap: () => _openProjet(context, projet),
                onLongPress: projet.isSystem
                    ? null
                    : () => showProjetContextMenu(
                        context,
                        projet: projet,
                        onRefresh: onRefresh,
                      ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCreateProjectCard(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final projetId = await Navigator.push<String?>(
          context,
          MaterialPageRoute(builder: (_) => const CreateProjectWizardPage()),
        );
        if (projetId != null && context.mounted) {
          final projet = context.read<ProjetsProvider>().getProjetById(
            projetId,
          );
          if (projet != null) {
            _openProjet(context, projet);
          }
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: AppBrandPalette.coursGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          boxShadow: [
            BoxShadow(
              color: AppBrandPalette.coursAccent.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppBrandPalette.onGradient.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.create_new_folder_rounded,
                size: 22,
                color: AppBrandPalette.onGradient,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('courses.new_project'),
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppBrandPalette.onGradient,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.t('courses.new_project_sub'),
                    style: context.text.bodySmall?.copyWith(
                      color: AppBrandPalette.onGradientMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppBrandPalette.onGradient,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyProjetState(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppEmptyState(
        icon: Icons.folder_open_rounded,
        title: context.t('courses.no_projects_title'),
        subtitle: context.t('courses.no_projects_sub'),
      ),
    );
  }

  void _openProjet(BuildContext context, Projet projet) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProjetDetailPage(projetId: projet.id)),
    );
  }
}

class _SubTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SubTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.primary : c.textSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 7),
            Text(
              label,
              style: context.text.bodyMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
