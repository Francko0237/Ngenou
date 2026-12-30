import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/daily_challenge.dart';
import '../../core/models/deep_seek_model.dart';
import '../../core/providers/defis_provider.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_switch_tile.dart';
import '../../core/widgets/tutorial_overlay.dart';
import 'daily_defi_algo_solve_page.dart';
import 'widgets/defis_history_tab.dart';
import 'widgets/qcm_solve_widget.dart';

class DailyDefisPage extends StatefulWidget {
  const DailyDefisPage({super.key});

  @override
  State<DailyDefisPage> createState() => _DailyDefisPageState();
}

class _DailyDefisPageState extends State<DailyDefisPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _inclutAlgo = true;
  DeepSeekModel _selectedModel = DeepSeekModel.flash;

  // ── Clés pour le tutoriel ─────────────────────────────────────────────────
  final GlobalKey _modelSelectorKey = GlobalKey();
  final GlobalKey _tabBarKey = GlobalKey();
  final GlobalKey _bodyKey = GlobalKey();

  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DefisProvider>().loadTodaySession();
      _checkTutorial();
    });
  }

  Future<void> _checkTutorial() async {
    final show = await TutorialService.shouldShow('daily_defis');
    if (show && mounted) setState(() => _showTutorial = true);
  }

  void _dismissTutorial() {
    if (mounted) setState(() => _showTutorial = false);
  }

  List<TutorialStep> _buildTutorialSteps() {
    return [
      TutorialStep(
        targetKey: _tabBarKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        category: context.tRead('tutorials.defis_cat_tabs'),
        icon: Icons.local_fire_department_rounded,
        title: context.tRead('tutorials.defis_title_tabs'),
        description: context.tRead('tutorials.defis_desc_tabs'),
        highlights: context.tRead('tutorials.defis_hl_tabs').split('|'),
      ),
      TutorialStep(
        targetKey: _modelSelectorKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        category: context.tRead('tutorials.defis_cat_ai'),
        icon: Icons.auto_awesome_rounded,
        title: context.tRead('tutorials.defis_title_ai'),
        description: context.tRead('tutorials.defis_desc_ai'),
        highlights: context.tRead('tutorials.defis_hl_ai').split('|'),
      ),
      TutorialStep(
        targetKey: _bodyKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(16),
        category: context.tRead('tutorials.defis_cat_body'),
        icon: Icons.quiz_rounded,
        title: context.tRead('tutorials.defis_title_body'),
        description: context.tRead('tutorials.defis_desc_body'),
        highlights: context.tRead('tutorials.defis_hl_body').split('|'),
      ),
    ];
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: c.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Text(context.t('defis.title'), style: context.text.titleLarge),
              ],
            ),
            backgroundColor: Colors.transparent,
            elevation: 0,
            actions: [
              _buildModelSelector(context),
              const SizedBox(width: AppSpacing.sm),
            ],
            bottom: TabBar(
              key: _tabBarKey,
              controller: _tabController,
              labelColor: c.primary,
              unselectedLabelColor: c.textSecondary,
              indicatorColor: c.primary,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle: context.text.labelLarge,
              tabs: [
                Tab(text: context.t('defis.today_tab')),
                Tab(text: context.t('defis.history_tab')),
              ],
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isDesktop
                    ? 1120
                    : AppBreakpoints.feedMaxWidth,
              ),
              child: TabBarView(
                key: _bodyKey,
                controller: _tabController,
                children: [_buildTodayTab(context), const DefisHistoryTab()],
              ),
            ),
          ),
        ),
        // ── Tutoriel interactif ──────────────────────────────────────────────
        if (_showTutorial)
          TutorialOverlay(
            tutorialId: 'daily_defis',
            steps: _buildTutorialSteps(),
            onDone: _dismissTutorial,
          ),
      ],
    );
  }

  // ── Onglet aujourd'hui ─────────────────────────────────────────────────────

  Widget _buildTodayTab(BuildContext context) {
    return Consumer<DefisProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return _buildLoadingScreen(context);
        }
        if (provider.errorMessage != null) {
          return _buildErrorScreen(
            context,
            provider.errorMessage!,
            provider,
          );
        }
        final session = provider.todaySession;
        if (session == null) {
          return _buildLandingScreen(context, provider);
        }
        return _buildCardsScreen(context, session, provider);
      },
    );
  }

  // ── Chargement ─────────────────────────────────────────────────────────────

  Widget _buildLoadingScreen(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [c.primary, c.info]),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: c.onPrimary,
              size: 36,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            context.t('defis.generating_title'),
            style: context.text.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.t('defis.generating_sub'),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          CircularProgressIndicator(color: c.primary),
        ],
      ),
    );
  }

  // ── Erreur ─────────────────────────────────────────────────────────────────

  Widget _buildErrorScreen(
    BuildContext context,
    String error,
    DefisProvider provider,
  ) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 64,
              color: c.error,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              context.t('defis.gen_error_title'),
              style: context.text.titleLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              error,
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: context.t('common.retry'),
              icon: Icons.refresh_rounded,
              onPressed: () {
                provider.clearError();
                provider.generateTodaySession(
                  inclutAlgo: _inclutAlgo,
                  model: _selectedModel,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Landing / Génération ───────────────────────────────────────────────────

  Widget _buildLandingScreen(BuildContext context, DefisProvider provider) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final heroCard = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg + 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [c.cardSurfaceEnd, c.cardSurface]
              : [c.primary, c.info],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: isDark
            ? Border.all(color: c.primary.withValues(alpha: 0.28))
            : null,
        boxShadow: isDark
            ? AppShadows.cardDarkHover(c.primary)
            : [
                BoxShadow(
                  color: c.primary.withValues(alpha: 0.28),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark
                  ? c.primaryContainer
                  : Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.emoji_events_rounded,
              size: 48,
              color: isDark ? c.primary : Colors.white,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            context.t('defis.hero_title'),
            style: context.text.headlineMedium?.copyWith(
              color: isDark ? c.textPrimary : Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.t('defis.hero_subtitle'),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: isDark
                  ? c.textSecondary
                  : Colors.white.withValues(alpha: 0.9),
              height: 1.5,
            ),
          ),
        ],
      ),
    );

    final infoRow = Row(
      children: [
        _infoCard(
          context,
          Icons.quiz_rounded,
          context.t('defis.info_qcm_title'),
          context.t('defis.info_qcm_sub'),
        ),
        const SizedBox(width: AppSpacing.sm),
        _infoCard(
          context,
          Icons.terminal_rounded,
          context.t('defis.info_algo_title'),
          context.t('defis.info_algo_sub'),
        ),
        const SizedBox(width: AppSpacing.sm),
        _infoCard(
          context,
          Icons.touch_app_rounded,
          context.t('defis.info_free_title'),
          context.t('defis.info_free_sub'),
        ),
      ],
    );

    final controlsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        infoRow,
        const SizedBox(height: AppSpacing.lg),
        AppSwitchTile(
          icon: Icons.terminal_rounded,
          title: context.t('defis.algo_switch'),
          subtitle: _inclutAlgo
              ? context.t('defis.algo_switch_sub')
              : context.t('defis.algo_switch_off'),
          value: _inclutAlgo,
          onChanged: (v) => setState(() => _inclutAlgo = v),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          label: context.t('defis.generate_btn'),
          icon: Icons.auto_awesome_rounded,
          fullWidth: true,
          onPressed: () => provider.generateTodaySession(
            inclutAlgo: _inclutAlgo,
            model: _selectedModel,
          ),
        ),
      ],
    );

    if (context.isDesktop) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 5, child: heroCard),
            const SizedBox(width: 28),
            Expanded(flex: 5, child: controlsColumn),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: AppSpacing.sm),
          heroCard,
          const SizedBox(height: AppSpacing.lg),
          controlsColumn,
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  // ── Sélecteur de modèle (AppBar) ───────────────────────────────────────────

  Widget _buildModelSelector(BuildContext context) {
    final c = context.colors;
    final isPro = _selectedModel == DeepSeekModel.pro;
    final fg = isPro ? c.primary : c.textSecondary;

    return GestureDetector(
      key: _modelSelectorKey,
      onTap: () => _showModelPicker(context),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isPro ? c.primaryContainer : c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: isPro ? c.primary.withValues(alpha: 0.45) : c.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPro ? Icons.auto_awesome : Icons.bolt_rounded,
              size: 14,
              color: fg,
            ),
            const SizedBox(width: 4),
            Text(
              _selectedModel.label,
              style: context.text.labelSmall?.copyWith(color: fg),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.expand_more_rounded,
              size: 14,
              color: fg,
            ),
          ],
        ),
      ),
    );
  }

  void _showModelPicker(BuildContext context) {
    showAppModalBottomSheet<void>(
      context: context,
      builder: (_) => _ModelPickerSheet(
        currentModel: _selectedModel,
        onSelected: (m) => setState(() => _selectedModel = m),
      ),
    );
  }

  Widget _infoCard(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
  ) {
    final c = context.colors;
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Icon(icon, color: c.primary, size: 24),
            const SizedBox(height: 6),
            Text(
              title,
              style: context.text.titleSmall?.copyWith(fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  // ── Écran des 5 cartes ─────────────────────────────────────────────────────

  Widget _buildCardsScreen(
    BuildContext context,
    DailyChallengeSession session,
    DefisProvider provider,
  ) {
    final c = context.colors;
    final challenges = session.challenges;
    final score = session.score;
    final total = session.total;
    final done = challenges
        .where((ch) => ch.type == 'qcm' ? ch.userAnswerIndex != null : ch.isSolved)
        .length;

    if (context.isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Grille 2 colonnes des défis
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 24, 16, 48),
              child: Column(
                children: [
                  for (var i = 0; i < challenges.length; i += 2)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildDefiCard(
                            context,
                            challenges[i],
                            i,
                            provider,
                          ),
                        ),
                        const SizedBox(width: 14),
                        if (i + 1 < challenges.length)
                          Expanded(
                            child: _buildDefiCard(
                              context,
                              challenges[i + 1],
                              i + 1,
                              provider,
                            ),
                          )
                        else
                          const Expanded(child: SizedBox.shrink()),
                      ],
                    ),
                ],
              ),
            ),
          ),
          // Panneau latéral droit : Score & Progression
          SizedBox(
            width: 300,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 24, 24, 32),
              child: AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.t('daily.overview_title'),
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.primary,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                color: c.onPrimary,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$score / $total',
                                style: context.text.labelSmall?.copyWith(
                                  color: c.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: SizedBox(
                        width: 96,
                        height: 96,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 96,
                              height: 96,
                              child: CircularProgressIndicator(
                                value: total > 0 ? done / total : 0,
                                strokeWidth: 8,
                                backgroundColor: c.subtleSurface,
                                color: session.completed
                                    ? c.success
                                    : c.primary,
                              ),
                            ),
                            Text(
                              '$done / $total',
                              style: context.text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.t('defis.done_progress', {
                        'done': '$done',
                        'total': '$total',
                      }),
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    if (session.completed) ...[
                      const SizedBox(height: 14),
                      Center(
                        child: AppBadge(
                          label: context.t('defis.session_completed', {
                            'score': '$score',
                            'total': '$total',
                          }),
                          icon: Icons.check_circle_rounded,
                          tone: AppSemanticTone.success,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        // ── En-tête score + progression ──
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          decoration: BoxDecoration(
            color: c.cardSurface,
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.t('defis.done_progress', {'done': '$done', 'total': '$total'}),
                    style: context.text.labelLarge?.copyWith(
                      color: c.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.star_rounded,
                          color: c.onPrimary,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$score / $total',
                          style: context.text.labelSmall?.copyWith(
                            color: c.onPrimary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: total > 0 ? done / total : 0,
                  backgroundColor: c.subtleSurface,
                  valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                  minHeight: 6,
                ),
              ),
              if (session.completed) ...[
                const SizedBox(height: 10),
                AppBadge(
                  label: context.t('defis.session_completed', {'score': '$score', 'total': '$total'}),
                  icon: Icons.check_circle_rounded,
                  tone: AppSemanticTone.success,
                ),
              ],
            ],
          ),
        ),

        // ── Liste des 5 cartes ──
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: challenges.length,
            itemBuilder: (context, i) {
              return _buildDefiCard(
                context,
                challenges[i],
                i,
                provider,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDefiCard(
    BuildContext context,
    DailyChallenge challenge,
    int index,
    DefisProvider provider,
  ) {
    final c = context.colors;
    final isAlgo = challenge.type == 'algo';
    final answered = isAlgo
        ? (challenge.isSolved || challenge.isFailed)
        : challenge.userAnswerIndex != null;
    final isCorrect = isAlgo
        ? challenge.isSolved
        : (challenge.userAnswerIndex == challenge.bonneReponseIndex);

    // Couleur et icône selon statut
    Color statusColor;
    IconData statusIcon;
    String statusLabel;

    if (!answered) {
      statusColor = c.textSecondary;
      statusIcon = Icons.play_circle_outline_rounded;
      statusLabel = context.t('defis.status_todo');
    } else if (isCorrect) {
      statusColor = c.success;
      statusIcon = Icons.check_circle_rounded;
      statusLabel = context.t('defis.status_passed');
    } else {
      statusColor = c.error;
      statusIcon = Icons.cancel_rounded;
      statusLabel = context.t('defis.status_incorrect');
    }

    final typeColor = isAlgo ? c.warning : c.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
      child: AppCard(
        onTap: () => _openDefi(context, challenge, index, provider),
        child: Row(
          children: [
            // Numéro du défi
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Text(
                '${index + 1}',
                style: context.text.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: typeColor,
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Contenu
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        isAlgo ? Icons.terminal_rounded : Icons.quiz_rounded,
                        color: typeColor,
                        size: 14,
                      ),
                      Text(
                        isAlgo ? context.t('defis.type_algo') : context.t('defis.type_qcm'),
                        style: context.text.labelSmall?.copyWith(
                          color: typeColor,
                        ),
                      ),
                      AppBadge(
                        label: challenge.matiereNom,
                        tone: AppSemanticTone.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    challenge.question,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Statut
            Column(
              children: [
                Icon(statusIcon, color: statusColor, size: 26),
                const SizedBox(height: 2),
                Text(
                  statusLabel,
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 10,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Ouverture d'un défi ────────────────────────────────────────────────────

  void _openDefi(
    BuildContext context,
    DailyChallenge challenge,
    int index,
    DefisProvider provider,
  ) {
    if (challenge.type == 'algo') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DailyDefiAlgoSolvePage(
            challenge: challenge,
            challengeIndex: index,
            onSolved: () => provider.markAlgoSolved(index),
            onFailed: () => provider.markAlgoFailed(index),
          ),
        ),
      );
      return;
    }

    if (context.isDesktop) {
      showDialog<void>(
        context: context,
        builder: (ctx) {
          final c = ctx.colors;
          return Dialog(
            backgroundColor: c.cardSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: c.border),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ctx.t('defis.challenge_qcm_title', {
                              'index': '${index + 1}',
                            }),
                            style: ctx.text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: c.divider),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(22),
                      child: QcmSolveWidget(
                        key: ValueKey('qcm_desk_$index'),
                        challenge: challenge,
                        challengeIndex: index,
                        onAnswer: (optIdx) => provider.answerQcm(index, optIdx),
                        onNext: () => Navigator.pop(ctx),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
      return;
    }

    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: ctx.t('defis.challenge_qcm_title', {'index': '${index + 1}'}),
        heightFactor: 0.88,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md + 4),
          child: QcmSolveWidget(
            key: ValueKey('qcm_$index'),
            challenge: challenge,
            challengeIndex: index,
            onAnswer: (optIdx) {
              provider.answerQcm(index, optIdx);
            },
            onNext: () => Navigator.pop(ctx),
          ),
        ),
      ),
    );
  }
}

/// Bottom-sheet de sélection du modèle Ngenou.
class _ModelPickerSheet extends StatelessWidget {
  final DeepSeekModel currentModel;
  final ValueChanged<DeepSeekModel> onSelected;

  const _ModelPickerSheet({
    required this.currentModel,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return AppBottomSheet(
      title: context.t('defis.ai_model_title'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md + 4,
          AppSpacing.sm,
          AppSpacing.md + 4,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.t('defis.ai_model_sub'),
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            _modelTile(
              context,
              model: DeepSeekModel.flash,
              icon: Icons.bolt_rounded,
              iconColor: context.colors.info,
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            _modelTile(
              context,
              model: DeepSeekModel.pro,
              icon: Icons.auto_awesome,
              iconColor: context.colors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _modelTile(
    BuildContext context, {
    required DeepSeekModel model,
    required IconData icon,
    required Color iconColor,
  }) {
    final c = context.colors;
    final selected = currentModel == model;
    final bgColor = iconColor.withValues(alpha: 0.12);

    return GestureDetector(
      onTap: () {
        onSelected(model);
        Navigator.pop(context);
      },
      child: AnimatedContainer(
        duration: AppDurations.normal,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? bgColor : c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          border: Border.all(
            color: selected ? iconColor.withValues(alpha: 0.6) : c.border,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(AppRadius.sm + 2),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ngenou ${model.label}',
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    model.description,
                    style: context.text.bodySmall?.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: iconColor, size: 22),
          ],
        ),
      ),
    );
  }
}
