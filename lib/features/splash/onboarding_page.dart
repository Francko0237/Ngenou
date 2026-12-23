import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';

const _kOnboardingDone = 'ngenou_onboarding_done_v1';

/// Largeur maximale du contenu sur tablette / desktop.
const double _kOnboardingMaxWidth = AppBreakpoints.feedMaxWidth;

Future<bool> shouldShowOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  return !(prefs.getBool(_kOnboardingDone) ?? false);
}

Future<void> markOnboardingDone() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_kOnboardingDone, true);
}

/// Permet de réinitialiser l'onboarding (ex: pour revoir le guide)
Future<void> resetOnboarding() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_kOnboardingDone);
}

// ─────────────────────────────────────────────────────────────────────────────

class OnboardingPage extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingPage({super.key, required this.onDone});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  late AnimationController _slideController;
  late AnimationController _pulseController;
  late AnimationController _particleController;

  List<_OnboardingStep> get _steps => [
    _OnboardingStep(
      emoji: '🎓',
      title: AppL10n.tr('onboarding.step0_title'),
      subtitle: AppL10n.tr('onboarding.step0_sub'),
      body: AppL10n.tr('onboarding.step0_body'),
      gradient: AppBrandPalette.welcomeGradient,
      accentColor: AppBrandPalette.welcomeAccent,
      illustrationKey: 'welcome',
    ),
    _OnboardingStep(
      emoji: '📚',
      title: AppL10n.tr('onboarding.step1_title'),
      subtitle: AppL10n.tr('onboarding.step1_sub'),
      body: AppL10n.tr('onboarding.step1_body'),
      gradient: AppBrandPalette.coursGradient,
      accentColor: AppBrandPalette.coursAccent,
      illustrationKey: 'cours',
    ),
    _OnboardingStep(
      emoji: '💬',
      title: AppL10n.tr('onboarding.step2_title'),
      subtitle: AppL10n.tr('onboarding.step2_sub'),
      body: AppL10n.tr('onboarding.step2_body'),
      gradient: AppBrandPalette.aiGradient,
      accentColor: AppBrandPalette.aiAccent,
      illustrationKey: 'community',
    ),
    _OnboardingStep(
      emoji: '📅',
      title: AppL10n.tr('onboarding.step3_title'),
      subtitle: AppL10n.tr('onboarding.step3_sub'),
      body: AppL10n.tr('onboarding.step3_body'),
      gradient: AppBrandPalette.progressionGradient,
      accentColor: AppBrandPalette.progressionAccent,
      illustrationKey: 'progression',
    ),
    _OnboardingStep(
      emoji: '✨',
      title: AppL10n.tr('onboarding.step4_title'),
      subtitle: AppL10n.tr('onboarding.step4_sub'),
      body: AppL10n.tr('onboarding.step4_body'),
      gradient: AppBrandPalette.launchGradient,
      accentColor: AppBrandPalette.launchAccent,
      illustrationKey: 'ai',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();
  }

  @override
  void dispose() {
    _slideController.dispose();
    _pulseController.dispose();
    _particleController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _finish() async {
    await markOnboardingDone();
    widget.onDone();
  }

  void _onPageChanged(int index) {
    setState(() => _currentPage = index);
    _slideController.reset();
    _slideController.forward();
  }

  List<Widget> _buildFloatingParticles() {
    return List.generate(8, (i) {
      return AnimatedBuilder(
        animation: _particleController,
        builder: (context, _) {
          final t = (_particleController.value + i * 0.125) % 1.0;
          final size = MediaQuery.sizeOf(context);
          final x =
              (i * 0.13 + 0.05 + math.sin(t * 2 * math.pi + i) * 0.08)
                  .clamp(0.0, 1.0);
          final y = 1.0 - t;
          final opacity = (math.sin(t * math.pi)).clamp(0.0, 1.0) * 0.22;
          final particleSize = 5.0 + (i % 3) * 4.0;

          return Positioned(
            left: x * size.width,
            top: y * size.height,
            child: Opacity(
              opacity: opacity.toDouble(),
              child: Container(
                width: particleSize,
                height: particleSize,
                decoration: BoxDecoration(
                  color: AppBrandPalette.onGradient,
                  shape: i % 2 == 0 ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: i % 2 == 0
                      ? null
                      : BorderRadius.circular(AppSpacing.xs / 2),
                ),
              ),
            ),
          );
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_currentPage];
    final isLast = _currentPage == _steps.length - 1;

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: step.gradient,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Particules flottantes
              ..._buildFloatingParticles(),

              // Contenu principal
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _kOnboardingMaxWidth,
                  ),
                  child: Column(
                    children: [
                      // Barre du haut : Bouton passer
                      Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            right: AppSpacing.lg,
                            top: AppSpacing.sm,
                          ),
                          child: TextButton.icon(
                            onPressed: _finish,
                            style: TextButton.styleFrom(
                              foregroundColor: AppBrandPalette.onGradient
                                  .withValues(alpha: 0.85),
                              backgroundColor: AppBrandPalette.onGradient
                                  .withValues(alpha: 0.12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: Text(
                              context.t('common.skip'),
                              style: context.text.labelLarge?.copyWith(
                                color: AppBrandPalette.onGradient,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Carousel de pages
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          onPageChanged: _onPageChanged,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _steps.length,
                          itemBuilder: (context, index) {
                            return _OnboardingStepView(
                              step: _steps[index],
                              slideController: _slideController,
                              pulseController: _pulseController,
                            );
                          },
                        ),
                      ),

                      // Indicateurs de pagination
                      _PageIndicators(
                        count: _steps.length,
                        current: _currentPage,
                      ),

                      const SizedBox(height: 28),

                      // Barre d'actions du bas
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: Row(
                          children: [
                            AnimatedOpacity(
                              opacity: _currentPage > 0 ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              child: IgnorePointer(
                                ignoring: _currentPage == 0,
                                child: Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: AppBrandPalette.onGradient
                                        .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.bubble,
                                    ),
                                    border: Border.all(
                                      color: AppBrandPalette.onGradient
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: IconButton(
                                    onPressed: _prevPage,
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      color: AppBrandPalette.onGradient,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const Spacer(),
                            _NextButton(
                              isLast: isLast,
                              pulseController: _pulseController,
                              onTap: _nextPage,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Vue d'une étape ──────────────────────────────────────────────────────────

class _OnboardingStepView extends StatelessWidget {
  final _OnboardingStep step;
  final AnimationController slideController;
  final AnimationController pulseController;

  const _OnboardingStepView({
    required this.step,
    required this.slideController,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    final slideUp = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: slideController, curve: Curves.easeOutCubic),
    );

    final fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: slideController, curve: Curves.easeOut),
    );

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: AppSpacing.sm),
          // Illustration visuelle stylisée
          AnimatedBuilder(
            animation: pulseController,
            builder: (context, child) {
              final scale = 1.0 + pulseController.value * 0.03;
              return Transform.scale(scale: scale, child: child);
            },
            child: _VisualIllustration(step: step),
          ),

          const SizedBox(height: 36),

          // Textes et badges
          SlideTransition(
            position: slideUp,
            child: FadeTransition(
              opacity: fadeIn,
              child: Column(
                children: [
                  // Badge sous-titre
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppBrandPalette.onGradient.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppBrandPalette.onGradient.withValues(
                          alpha: 0.35,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          step.emoji,
                          style: context.text.labelLarge?.copyWith(
                            color: AppBrandPalette.onGradient,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          step.subtitle,
                          style: context.text.labelSmall?.copyWith(
                            color: AppBrandPalette.onGradient.withValues(
                              alpha: 0.95,
                            ),
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    step.title,
                    textAlign: TextAlign.center,
                    style: context.text.headlineMedium?.copyWith(
                      color: AppBrandPalette.onGradient,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Text(
                      step.body,
                      textAlign: TextAlign.center,
                      style: context.text.bodyLarge?.copyWith(
                        color: AppBrandPalette.onGradient.withValues(
                          alpha: 0.9,
                        ),
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

// ─── Illustrations Interactives Mockup Style ───────────────────────────────────

class _VisualIllustration extends StatelessWidget {
  final _OnboardingStep step;

  const _VisualIllustration({required this.step});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      height: 210,
      decoration: BoxDecoration(
        color: AppBrandPalette.onGradient.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(
          color: AppBrandPalette.onGradient.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppBrandPalette.shadow.withValues(alpha: 0.18),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Center(
        child: _buildMockupContent(context, step.illustrationKey),
      ),
    );
  }

  Widget _buildMockupContent(BuildContext context, String key) {
    switch (key) {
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
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient.withValues(alpha: 0.22),
            shape: BoxShape.circle,
            border: Border.all(
              color: AppBrandPalette.onGradient.withValues(alpha: 0.55),
              width: 2,
            ),
          ),
          padding: const EdgeInsets.all(10),
          child: Image.asset(
            'assets/images/logo.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.school_rounded,
              size: 40,
              color: AppBrandPalette.onGradient,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            context.t('onboarding.app_badge'),
            style: context.text.labelSmall?.copyWith(
              color: AppBrandPalette.welcomeAccent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCourseMockup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppBrandPalette.onGradient.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.folder_rounded,
                color: AppBrandPalette.onGradient,
                size: 18,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                context.t('onboarding.mock_course_folder'),
                style: context.text.bodyMedium?.copyWith(
                  color: AppBrandPalette.onGradient,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppBrandPalette.illustrationSuccess,
                size: 18,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_course_title'),
                  style: context.text.labelSmall?.copyWith(
                    color: AppBrandPalette.onGradient,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: 0.85,
            minHeight: 6,
            backgroundColor: AppBrandPalette.onGradient.withValues(alpha: 0.24),
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppBrandPalette.illustrationSuccess,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.t('onboarding.mock_course_meta'),
          style: context.text.labelSmall?.copyWith(
            color: AppBrandPalette.onGradientMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildCommunityMockup(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.groups_rounded,
                color: AppBrandPalette.onGradient,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_comm_group'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: AppBrandPalette.onGradient,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppBrandPalette.illustrationSuccess,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  context.t('onboarding.mock_comm_badge'),
                  style: const TextStyle(
                    fontSize: 9.5,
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.mic_rounded,
                color: AppBrandPalette.onLightSurface,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.t('onboarding.mock_comm_msg'),
                  style: context.text.labelSmall?.copyWith(
                    color: AppBrandPalette.onLightSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Text('👍', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAiMockup(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Bulle élève
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppBrandPalette.onGradient.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: Text(
              context.t('onboarding.mock_ai_q'),
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Bulle IA
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: AppBrandPalette.onGradient,
                shape: BoxShape.circle,
              ),
              child: Image.asset(
                'assets/images/launcher_icon.png',
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.psychology_rounded,
                  size: 14,
                  color: AppBrandPalette.onLightSurface,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppBrandPalette.onGradient.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Text(
                  context.t('onboarding.mock_ai_a'),
                  style: context.text.labelSmall?.copyWith(
                    color: AppBrandPalette.onLightSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgressionMockup(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // Flamme Série
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppBrandPalette.illustrationStreak.withValues(
                  alpha: 0.3,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppBrandPalette.onGradient.withValues(alpha: 0.4),
                ),
              ),
              alignment: Alignment.center,
              child: const Text(
                '🔥',
                style: TextStyle(fontSize: 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.t('onboarding.mock_streak_days'),
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
              ),
            ),
            Text(
              context.t('onboarding.mock_streak_active'),
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradientMuted,
              ),
            ),
          ],
        ),
        Container(
          width: 1,
          height: 60,
          color: AppBrandPalette.onGradient.withValues(alpha: 0.24),
        ),
        // Score Maîtrise
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppBrandPalette.illustrationMastery.withValues(
                  alpha: 0.3,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppBrandPalette.onGradient.withValues(alpha: 0.4),
                ),
              ),
              alignment: Alignment.center,
              child: const Text(
                '📅',
                style: TextStyle(fontSize: 26),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.t('onboarding.level_2'),
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
              ),
            ),
            Text(
              context.t('onboarding.learner'),
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradientMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Indicateurs ─────────────────────────────────────────────────────────────

class _PageIndicators extends StatelessWidget {
  final int count;
  final int current;

  const _PageIndicators({required this.count, required this.current});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          width: isActive ? 26 : 7,
          height: 7,
          decoration: BoxDecoration(
            color: isActive
                ? AppBrandPalette.onGradient
                : AppBrandPalette.onGradient.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(AppSpacing.xs),
          ),
        );
      }),
    );
  }
}

// ─── Bouton Suivant ───────────────────────────────────────────────────────────

class _NextButton extends StatelessWidget {
  final bool isLast;
  final AnimationController pulseController;
  final VoidCallback onTap;

  const _NextButton({
    required this.isLast,
    required this.pulseController,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulseController,
      builder: (context, _) {
        final glow = pulseController.value * 0.25 + 0.1;
        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isLast ? 24 : 26,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: AppBrandPalette.onGradient,
              borderRadius: BorderRadius.circular(AppRadius.button),
              boxShadow: [
                BoxShadow(
                  color: AppBrandPalette.shadow.withValues(alpha: glow),
                  blurRadius: 16 + pulseController.value * 6,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isLast ? context.t('onboarding.lets_go') : context.t('common.next'),
                  style: context.text.labelLarge?.copyWith(
                    color: AppBrandPalette.onLightSurface,
                  ),
                ),
                if (!isLast) ...[
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppBrandPalette.onLightSurface,
                    size: 16,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─── Modèles internes ─────────────────────────────────────────────────────────

class _OnboardingStep {
  final String emoji;
  final String title;
  final String subtitle;
  final String body;
  final List<Color> gradient;
  final Color accentColor;
  final String illustrationKey;

  const _OnboardingStep({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.gradient,
    required this.accentColor,
    required this.illustrationKey,
  });
}
