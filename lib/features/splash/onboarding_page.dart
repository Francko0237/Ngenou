import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/design/design_system.dart';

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

  final List<_OnboardingStep> _steps = const [
    _OnboardingStep(
      emoji: '🚀',
      title: 'Bienvenue sur Ngenou',
      subtitle: 'Ton assistant d\'apprentissage intelligent',
      body:
          'Une méthode moderne, stimulante et sans stress pour apprendre, pratiquer et exceller dans toutes tes matières.',
      gradient: AppBrandPalette.welcomeGradient,
      accentColor: AppBrandPalette.welcomeAccent,
      illustrationKey: 'welcome',
    ),
    _OnboardingStep(
      emoji: '📚',
      title: 'Cours & Notions',
      subtitle: 'Apprends à ton propre rythme',
      body:
          'Chaque cours est découpé en notions claires. Lis la leçon, pratique quand tu le souhaites (les exercices sont facultatifs) et valide ta progression.',
      gradient: AppBrandPalette.coursGradient,
      accentColor: AppBrandPalette.coursAccent,
      illustrationKey: 'cours',
    ),
    _OnboardingStep(
      emoji: '🤖',
      title: 'Tuteur IA Ngenou',
      subtitle: 'Une réponse claire 24h/24',
      body:
          'Un doute sur un théorème, un code ou une méthode ? Pose ta question à ton tuteur IA pour des explications simples, avec des exemples concrets.',
      gradient: AppBrandPalette.aiGradient,
      accentColor: AppBrandPalette.aiAccent,
      illustrationKey: 'ai',
    ),
    _OnboardingStep(
      emoji: '🔥',
      title: 'Séries & Progression',
      subtitle: 'Reste motivé au quotidien',
      body:
          'Suis tes séries de jours actifs, le pourcentage de notions maîtrisées et synchronise tes révisions avec ton planning intelligent.',
      gradient: AppBrandPalette.progressionGradient,
      accentColor: AppBrandPalette.progressionAccent,
      illustrationKey: 'progression',
    ),
    _OnboardingStep(
      emoji: '🎯',
      title: 'Prêt pour le premier pas ?',
      subtitle: '3 missions simples pour démarrer',
      body:
          'Ton tableau de bord t\'attend avec une checklist guidée : ouvre un cours, teste l\'IA et découvre ton bilan.',
      gradient: AppBrandPalette.launchGradient,
      accentColor: AppBrandPalette.launchAccent,
      illustrationKey: 'launch',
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
                              'Passer',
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
      case 'ai':
        return _buildAiMockup(context);
      case 'progression':
        return _buildProgressionMockup(context);
      case 'launch':
        return _buildLaunchMockup(context);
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
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppBrandPalette.onGradient.withValues(alpha: 0.25),
            shape: BoxShape.circle,
            border: Border.all(
              color: AppBrandPalette.onGradient.withValues(alpha: 0.5),
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            '🎓',
            style: context.text.headlineMedium?.copyWith(
              fontSize: 38,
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
            'Ngenou Study v2.0',
            style: context.text.labelSmall?.copyWith(
              color: AppBrandPalette.welcomeAccent,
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
                Icons.menu_book_rounded,
                color: AppBrandPalette.onGradient,
                size: 18,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Algorithmique & Code',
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
                  'Notion : Les Variables',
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
          'Exercices facultatifs • Maîtrise 85%',
          style: context.text.labelSmall?.copyWith(
            color: AppBrandPalette.onGradientMuted,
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
              'Un conseil pour l\'examen ?',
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
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                color: AppBrandPalette.onGradient,
                shape: BoxShape.circle,
              ),
              child: Text(
                '🤖',
                style: context.text.labelSmall?.copyWith(
                  fontSize: 12,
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
                  'Fais 2 notions par jour et garde ta série active ! ✨',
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
              child: Text(
                '🔥',
                style: context.text.headlineMedium?.copyWith(
                  fontSize: 28,
                  color: AppBrandPalette.onGradient,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '3 Jours',
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
              ),
            ),
            Text(
              'Série active',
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
              child: Text(
                '🏆',
                style: context.text.headlineMedium?.copyWith(
                  fontSize: 26,
                  color: AppBrandPalette.onGradient,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Niveau 2',
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
              ),
            ),
            Text(
              'Apprenant',
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradientMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLaunchMockup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Missions de départ :',
          style: context.text.labelLarge?.copyWith(
            color: AppBrandPalette.onGradient,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _miniMissionRow(context, '1. Ouvrir un 1er cours', true),
        const SizedBox(height: 6),
        _miniMissionRow(context, '2. Poser une question à l\'IA', false),
        const SizedBox(height: 6),
        _miniMissionRow(context, '3. Consulter mon bilan', false),
      ],
    );
  }

  Widget _miniMissionRow(BuildContext context, String title, bool done) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppBrandPalette.onGradient.withValues(
          alpha: done ? 0.28 : 0.12,
        ),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 14,
            color: done
                ? AppBrandPalette.illustrationSuccess
                : AppBrandPalette.onGradientMuted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: context.text.labelSmall?.copyWith(
                color: AppBrandPalette.onGradient,
                fontWeight: done ? FontWeight.w600 : FontWeight.w400,
              ),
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
                  isLast ? 'C\'est parti ! 🚀' : 'Suivant',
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
