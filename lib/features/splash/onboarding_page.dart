import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/services/auth_service.dart';

const _kLegacyOnboardingDone = 'ngenou_onboarding_done_v1';

String _onboardingKeyForUser(String uid) => 'ngenou_onboarding_done_$uid';

Future<bool> shouldShowOnboarding() async {
  if (!AuthService.isAuthenticated) return false;
  final user = AuthService.currentUser;
  if (user == null) return false;
  final prefs = await SharedPreferences.getInstance();
  return !(prefs.getBool(_onboardingKeyForUser(user.id)) ?? false);
}

Future<void> markOnboardingDone({bool syncRemote = true}) async {
  final user = AuthService.currentUser;
  if (user == null) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_onboardingKeyForUser(user.id), true);
  if (syncRemote) {
    unawaited(AuthService.markRemoteOnboardingCompleted());
  }
}

/// Permet de réinitialiser l'onboarding pour l'utilisateur courant.
Future<void> resetOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  final uid = AuthService.currentUser?.id;
  if (uid != null) {
    await prefs.remove(_onboardingKeyForUser(uid));
  }
  await prefs.remove(_kLegacyOnboardingDone);
}

// ─────────────────────────────────────────────────────────────────────────────

class OnboardingPage extends StatefulWidget {
  final VoidCallback onDone;
  final bool isReplay;

  const OnboardingPage({
    super.key,
    required this.onDone,
    this.isReplay = false,
  });

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  late AnimationController _slideController;
  late AnimationController _pulseController;

  List<_OnboardingStep> _buildSteps(BuildContext context, AppColorTokens c) => [
    _OnboardingStep(
      icon: Icons.school_rounded,
      title: context.t('onboarding.step0_title'),
      subtitle: context.t('onboarding.step0_sub'),
      body: context.t('onboarding.step0_body'),
      accentColor: c.primary,
      illustrationKey: 'welcome',
      highlights: [
        context.t('onboarding.pillar_learn'),
        context.t('onboarding.pillar_understand'),
        context.t('onboarding.pillar_master'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.folder_copy_rounded,
      title: context.t('onboarding.step1_title'),
      subtitle: context.t('onboarding.step1_sub'),
      body: context.t('onboarding.step1_body'),
      accentColor: c.info,
      illustrationKey: 'cours',
      highlights: [
        context.t('onboarding.mock_course_folder'),
        context.t('onboarding.mock_course_offline'),
        context.t('onboarding.learner'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.groups_rounded,
      title: context.t('onboarding.step2_title'),
      subtitle: context.t('onboarding.step2_sub'),
      body: context.t('onboarding.step2_body'),
      accentColor: c.success,
      illustrationKey: 'community',
      highlights: [
        context.t('onboarding.mock_comm_msg'),
        context.t('onboarding.mock_comm_reply'),
        context.t('onboarding.mock_course_offline'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.calendar_month_rounded,
      title: context.t('onboarding.step3_title'),
      subtitle: context.t('onboarding.step3_sub'),
      body: context.t('onboarding.step3_body'),
      accentColor: c.warning,
      illustrationKey: 'progression',
      highlights: [
        context.t('onboarding.level_2'),
        context.t('onboarding.learner'),
        context.t('onboarding.mock_streak_days'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.auto_awesome_rounded,
      title: context.t('onboarding.step4_title'),
      subtitle: context.t('onboarding.step4_sub'),
      body: context.t('onboarding.step4_body'),
      accentColor: c.primary,
      illustrationKey: 'ai',
      highlights: [
        context.t('onboarding.mock_ai_offline'),
        context.t('onboarding.pillar_understand'),
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _slideController.dispose();
    _pulseController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage(int totalSteps) {
    if (_currentPage < totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _finish() async {
    if (!widget.isReplay) {
      await markOnboardingDone();
    }
    widget.onDone();
  }

  void _onPageChanged(int index) {
    setState(() => _currentPage = index);
    _slideController.reset();
    _slideController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final steps = _buildSteps(context, c);
    final step = steps[_currentPage];
    final isLast = _currentPage == steps.length - 1;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 760;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: c.background,
        body: Stack(
        children: [
          // Halos ambiants doux respectant le thème clair / sombre
          Positioned(
            top: -120,
            right: -90,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOut,
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    step.accentColor.withValues(alpha: isDark ? 0.18 : 0.10),
                    step.accentColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            left: -100,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOut,
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c.primary.withValues(alpha: isDark ? 0.14 : 0.08),
                    c.primary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isWide ? 960 : 560),
                child: Column(
                  children: [
                    // ── Barre supérieure : Logo + compteur + Thème + Passer ──
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm + 2,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: c.cardSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: c.border),
                            ),
                            child: Image.asset(
                              'assets/images/logo.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.school_rounded,
                                size: 18,
                                color: c.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            'Ngenou',
                            style: context.text.titleSmall?.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.subtleSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              border: Border.all(color: c.border),
                            ),
                            child: Text(
                              '${_currentPage + 1}/${steps.length}',
                              style: context.text.labelSmall?.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Semantics(
                            button: true,
                            label: context.t(
                              'onboarding.theme_toggle_tooltip',
                            ),
                            child: InkWell(
                              onTap: () => context
                                  .read<ThemeProvider>()
                                  .toggleTheme(
                                    isDark ? ThemeMode.light : ThemeMode.dark,
                                  ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.border),
                                ),
                                child: Icon(
                                  isDark
                                      ? Icons.light_mode_rounded
                                      : Icons.dark_mode_rounded,
                                  size: 18,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: _finish,
                            style: TextButton.styleFrom(
                              foregroundColor: c.textSecondary,
                              backgroundColor: c.cardSurface,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 8,
                              ),
                              side: BorderSide(color: c.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 15),
                            label: Text(
                              context.t('common.skip'),
                              style: context.text.labelMedium?.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Carousel principal ────────────────────────────────────
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        onPageChanged: _onPageChanged,
                        physics: const BouncingScrollPhysics(),
                        itemCount: steps.length,
                        itemBuilder: (context, index) {
                          return _OnboardingStepView(
                            step: steps[index],
                            isWide: isWide,
                            slideController: _slideController,
                            pulseController: _pulseController,
                          );
                        },
                      ),
                    ),

                    // ── Indicateurs & actions du bas ──────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.lg,
                      ),
                      child: Column(
                        children: [
                          _PageIndicators(
                            count: steps.length,
                            current: _currentPage,
                            activeColor: step.accentColor,
                          ),
                          const SizedBox(height: 22),
                          Row(
                            children: [
                              AnimatedOpacity(
                                opacity: _currentPage > 0 ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 200),
                                child: IgnorePointer(
                                  ignoring: _currentPage == 0,
                                  child: InkWell(
                                    onTap: _prevPage,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.button,
                                    ),
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: c.cardSurface,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.button,
                                        ),
                                        border: Border.all(color: c.border),
                                      ),
                                      child: Icon(
                                        Icons.arrow_back_rounded,
                                        color: c.textPrimary,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              _NextButton(
                                isLast: isLast,
                                accentColor: step.accentColor,
                                onTap: () => _nextPage(steps.length),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

// ─── Vue d'une étape (responsive mobile / desktop) ───────────────────────────

class _OnboardingStepView extends StatelessWidget {
  final _OnboardingStep step;
  final bool isWide;
  final AnimationController slideController;
  final AnimationController pulseController;

  const _OnboardingStepView({
    required this.step,
    required this.isWide,
    required this.slideController,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    final slideUp = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: slideController, curve: Curves.easeOutCubic),
    );
    final fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: slideController, curve: Curves.easeOut),
    );

    final mockup = AnimatedBuilder(
      animation: pulseController,
      builder: (context, child) {
        final scale = 1.0 + pulseController.value * 0.018;
        return Transform.scale(scale: scale, child: child);
      },
      child: _ThemedMockupCard(step: step, isWide: isWide),
    );

    final copy = SlideTransition(
      position: slideUp,
      child: FadeTransition(
        opacity: fadeIn,
        child: _StepCopy(step: step, centered: !isWide),
      ),
    );

    if (isWide) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 5, child: Center(child: mockup)),
              const SizedBox(width: 44),
              Expanded(flex: 6, child: copy),
            ],
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            mockup,
            const SizedBox(height: 28),
            copy,
          ],
        ),
      ),
    );
  }
}

class _StepCopy extends StatelessWidget {
  final _OnboardingStep step;
  final bool centered;

  const _StepCopy({required this.step, required this.centered});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: step.accentColor.withValues(alpha: isDark ? 0.18 : 0.10),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: step.accentColor.withValues(alpha: 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(step.icon, size: 15, color: step.accentColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  step.subtitle,
                  style: context.text.labelSmall?.copyWith(
                    color: step.accentColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          step.title,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: context.text.headlineMedium?.copyWith(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            step.body,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: context.text.bodyLarge?.copyWith(
              color: c.textSecondary,
              height: 1.55,
            ),
          ),
        ),
        if (step.highlights.isNotEmpty) ...[
          const SizedBox(height: 18),
          Wrap(
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final label in step.highlights)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: step.accentColor,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: context.text.labelSmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ─── Cartes Mockup thématiques Light & Dark ───────────────────────────────────

class _ThemedMockupCard extends StatelessWidget {
  final _OnboardingStep step;
  final bool isWide;

  const _ThemedMockupCard({required this.step, required this.isWide});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: isWide ? 340 : 296,
      constraints: BoxConstraints(minHeight: isWide ? 260 : 216),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(
          color: step.accentColor.withValues(alpha: isDark ? 0.30 : 0.18),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: step.accentColor.withValues(alpha: isDark ? 0.18 : 0.08),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Center(child: _buildMockupContent(context)),
    );
  }

  Widget _buildMockupContent(BuildContext context) {
    switch (step.illustrationKey) {
      case 'cours':
        return _buildCourseMockup(context);
      case 'community':
        return _buildCommunityMockup(context);
      case 'ai':
        return _buildAiMockup(context);
      case 'progression':
        return _buildProgressionMockup(context);
      case 'welcome':
      default:
        return _buildWelcomeMockup(context);
    }
  }

  Widget _buildWelcomeMockup(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: isDark ? 0.18 : 0.10),
            shape: BoxShape.circle,
            border: Border.all(
              color: c.primary.withValues(alpha: 0.38),
              width: 2,
            ),
          ),
          padding: const EdgeInsets.all(12),
          child: Image.asset(
            'assets/images/logo.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                Icon(Icons.school_rounded, size: 40, color: c.primary),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Ngenou',
          style: context.text.titleLarge?.copyWith(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        _MiniPill(
          label:
              '${context.t('onboarding.pillar_learn')} • ${context.t('onboarding.pillar_understand')} • ${context.t('onboarding.pillar_master')}',
          color: c.primary,
        ),
      ],
    );
  }

  Widget _buildCourseMockup(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: step.accentColor.withValues(
                    alpha: isDark ? 0.22 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.folder_rounded,
                  color: step.accentColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_course_folder'),
                  style: context.text.labelLarge?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                Icons.drag_indicator_rounded,
                size: 18,
                color: c.textDisabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.success.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: c.success, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.t('onboarding.mock_course_title'),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: 0.85,
                  minHeight: 6,
                  backgroundColor: c.border,
                  valueColor: AlwaysStoppedAnimation<Color>(c.success),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _MiniPill(
              icon: Icons.search_rounded,
              label: context.t('onboarding.mock_course_offline'),
              color: step.accentColor,
            ),
            const Spacer(),
            Text(
              '85%',
              style: context.text.labelSmall?.copyWith(
                color: c.success,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCommunityMockup(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const bars = [8.0, 15.0, 22.0, 12.0, 20.0, 10.0, 18.0, 14.0, 9.0, 16.0];

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: step.accentColor.withValues(
                  alpha: isDark ? 0.24 : 0.14,
                ),
                child: Icon(
                  Icons.groups_rounded,
                  size: 16,
                  color: step.accentColor,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_comm_group'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: c.error,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  context.t('onboarding.mock_comm_badge'),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: isDark ? 0.20 : 0.10),
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.primary.withValues(alpha: 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.only(left: 8),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: c.primary, width: 3)),
                ),
                child: Text(
                  context.t('onboarding.mock_comm_reply'),
                  style: context.text.labelSmall?.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.play_arrow_rounded, color: c.primary, size: 22),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (int i = 0; i < bars.length; i++)
                          Container(
                            width: 3,
                            height: bars[i],
                            decoration: BoxDecoration(
                              color: i < 5
                                  ? c.primary
                                  : c.primary.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '0:18',
                    style: context.text.labelSmall?.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: c.border),
            ),
            child: Text(
              '👍 4  🔥 2',
              style: context.text.labelSmall?.copyWith(color: c.textPrimary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgressionMockup(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: step.accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(
              color: step.accentColor.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.schedule_rounded, color: step.accentColor, size: 19),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_plan_slot'),
                  style: context.text.labelLarge?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: c.warning,
                      size: 24,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      context.t('onboarding.mock_streak_days'),
                      style: context.text.labelSmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.t('onboarding.mock_streak_active'),
                      style: context.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.picture_as_pdf_rounded,
                      color: c.primary,
                      size: 24,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      context.t('onboarding.level_2'),
                      style: context.text.labelSmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.t('onboarding.learner'),
                      style: context.text.labelSmall?.copyWith(
                        color: c.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAiMockup(BuildContext context) {
    final c = context.colors;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.primary,
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: Text(
              context.t('onboarding.mock_ai_q'),
              style: context.text.bodySmall?.copyWith(
                color: c.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: c.primaryContainer,
                shape: BoxShape.circle,
                border: Border.all(color: c.primary.withValues(alpha: 0.3)),
              ),
              child: Image.asset(
                'assets/images/launcher_icon.png',
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: c.primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border),
                ),
                child: Text(
                  context.t('onboarding.mock_ai_a'),
                  style: context.text.bodySmall?.copyWith(
                    color: c.textPrimary,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: _MiniPill(
            icon: Icons.cloud_done_rounded,
            label: context.t('onboarding.mock_ai_offline'),
            color: c.success,
          ),
        ),
      ],
    );
  }
}

class _MiniPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color color;

  const _MiniPill({this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Indicateurs ─────────────────────────────────────────────────────────────

class _PageIndicators extends StatelessWidget {
  final int count;
  final int current;
  final Color activeColor;

  const _PageIndicators({
    required this.count,
    required this.current,
    required this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          width: isActive ? 28 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? activeColor : c.border.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        );
      }),
    );
  }
}

// ─── Bouton Suivant / C'est parti ────────────────────────────────────────────

class _NextButton extends StatelessWidget {
  final bool isLast;
  final Color accentColor;
  final VoidCallback onTap;

  const _NextButton({
    required this.isLast,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: accentColor,
        foregroundColor: c.onPrimary,
        padding: EdgeInsets.symmetric(
          horizontal: isLast ? 26 : 24,
          vertical: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        elevation: 0,
      ),
      iconAlignment: IconAlignment.end,
      icon: Icon(
        isLast ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
        size: 18,
      ),
      label: Text(
        isLast ? context.t('onboarding.lets_go') : context.t('common.next'),
        style: context.text.labelLarge?.copyWith(
          color: c.onPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ─── Modèle interne ──────────────────────────────────────────────────────────

class _OnboardingStep {
  final IconData icon;
  final String title;
  final String subtitle;
  final String body;
  final Color accentColor;
  final String illustrationKey;
  final List<String> highlights;

  const _OnboardingStep({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.accentColor,
    required this.illustrationKey,
    this.highlights = const [],
  });
}
