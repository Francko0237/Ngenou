import 'dart:async';
import 'dart:math' as math;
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
  late AnimationController _particleController;

  List<_OnboardingStep> _buildSteps(BuildContext context) => [
    _OnboardingStep(
      icon: Icons.school_rounded,
      title: context.t('onboarding.step0_title'),
      subtitle: context.t('onboarding.step0_sub'),
      body: context.t('onboarding.step0_body'),
      lightGradient: const [
        Color(0xFF3B5BDB),
        Color(0xFF4C6EF5),
        Color(0xFF228BE6),
      ],
      darkGradient: const [
        Color(0xFF0D132B),
        Color(0xFF1E1B4B),
        Color(0xFF172554),
      ],
      glowColor: const Color(0xFF74C0FC),
      ctaTextColor: const Color(0xFF2F4AC4),
      illustrationKey: 'welcome',
      orbitIcons: const [
        Icons.auto_stories_rounded,
        Icons.groups_rounded,
        Icons.auto_awesome_rounded,
        Icons.local_fire_department_rounded,
      ],
      highlights: [
        context.t('onboarding.pillar_learn'),
        context.t('onboarding.pillar_understand'),
        context.t('onboarding.pillar_master'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.auto_stories_rounded,
      title: context.t('onboarding.step1_title'),
      subtitle: context.t('onboarding.step1_sub'),
      body: context.t('onboarding.step1_body'),
      lightGradient: const [
        Color(0xFF1D4ED8),
        Color(0xFF0284C7),
        Color(0xFF0D9488),
      ],
      darkGradient: const [
        Color(0xFF091426),
        Color(0xFF0C2D48),
        Color(0xFF0E3A3C),
      ],
      glowColor: const Color(0xFF5EEAD4),
      ctaTextColor: const Color(0xFF0369A1),
      illustrationKey: 'cours',
      orbitIcons: const [
        Icons.folder_rounded,
        Icons.cloud_done_rounded,
        Icons.picture_as_pdf_rounded,
        Icons.search_rounded,
      ],
      highlights: [
        context.t('onboarding.mock_course_folder'),
        context.t('onboarding.mock_course_offline'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.groups_rounded,
      title: context.t('onboarding.step2_title'),
      subtitle: context.t('onboarding.step2_sub'),
      body: context.t('onboarding.step2_body'),
      lightGradient: const [
        Color(0xFF059669),
        Color(0xFF0D9488),
        Color(0xFF0284C7),
      ],
      darkGradient: const [
        Color(0xFF061C18),
        Color(0xFF0C352E),
        Color(0xFF0B2A3D),
      ],
      glowColor: const Color(0xFF6EE7B7),
      ctaTextColor: const Color(0xFF047857),
      illustrationKey: 'community',
      orbitIcons: const [
        Icons.forum_rounded,
        Icons.mic_rounded,
        Icons.favorite_rounded,
        Icons.public_rounded,
      ],
      highlights: [
        context.t('onboarding.mock_comm_msg'),
        context.t('onboarding.mock_comm_reply'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.local_fire_department_rounded,
      title: context.t('onboarding.step3_title'),
      subtitle: context.t('onboarding.step3_sub'),
      body: context.t('onboarding.step3_body'),
      lightGradient: const [
        Color(0xFF7C3AED),
        Color(0xFFC026D3),
        Color(0xFFEA580C),
      ],
      darkGradient: const [
        Color(0xFF1B0E2E),
        Color(0xFF3B1240),
        Color(0xFF421C14),
      ],
      glowColor: const Color(0xFFFDA4AF),
      ctaTextColor: const Color(0xFF9333EA),
      illustrationKey: 'progression',
      orbitIcons: const [
        Icons.calendar_month_rounded,
        Icons.emoji_events_rounded,
        Icons.bolt_rounded,
        Icons.alarm_rounded,
      ],
      highlights: [
        context.t('onboarding.level_2'),
        context.t('onboarding.mock_streak_days'),
      ],
    ),
    _OnboardingStep(
      icon: Icons.auto_awesome_rounded,
      title: context.t('onboarding.step4_title'),
      subtitle: context.t('onboarding.step4_sub'),
      body: context.t('onboarding.step4_body'),
      lightGradient: const [
        Color(0xFF4338CA),
        Color(0xFF6D28D9),
        Color(0xFF2563EB),
      ],
      darkGradient: const [
        Color(0xFF0C0A20),
        Color(0xFF201454),
        Color(0xFF121C44),
      ],
      glowColor: const Color(0xFFC4B5FD),
      ctaTextColor: const Color(0xFF4F46E5),
      illustrationKey: 'ai',
      orbitIcons: const [
        Icons.auto_awesome_rounded,
        Icons.psychology_rounded,
        Icons.mic_rounded,
        Icons.lightbulb_rounded,
      ],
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
      duration: const Duration(milliseconds: 520),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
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

  void _nextPage(int totalSteps) {
    if (_currentPage < totalSteps - 1) {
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

  List<Widget> _buildFloatingParticles() {
    return List.generate(10, (i) {
      return AnimatedBuilder(
        animation: _particleController,
        builder: (context, _) {
          final size = MediaQuery.sizeOf(context);
          final t = (_particleController.value + i * 0.1) % 1.0;
          final x =
              (0.06 + (i * 0.095) + math.sin(t * 2 * math.pi + i * 1.1) * 0.04)
                  .clamp(0.0, 1.0);
          final y = 1.05 - t * 1.12;
          final opacity = (math.sin(t * math.pi)).clamp(0.0, 1.0) * 0.24;
          final particleSize = 5.0 + (i % 3) * 5.0;

          return Positioned(
            left: x * size.width,
            top: y * size.height,
            child: IgnorePointer(
              child: Opacity(
                opacity: opacity,
                child: Transform.rotate(
                  angle: i.isEven ? 0 : t * math.pi,
                  child: Container(
                    width: particleSize,
                    height: particleSize,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: i.isEven ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: i.isEven ? null : BorderRadius.circular(3),
                    ),
                  ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final steps = _buildSteps(context);
    final step = steps[_currentPage];
    final isLast = _currentPage == steps.length - 1;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 760;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark ? step.darkGradient : step.lightGradient,
            ),
          ),
          child: Stack(
            children: [
              // Halos lumineux atmosphériques
              Positioned(
                top: -110,
                right: -90,
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 550),
                    width: 340,
                    height: 340,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          step.glowColor.withValues(
                            alpha: isDark ? 0.28 : 0.26,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -130,
                left: -100,
                child: IgnorePointer(
                  child: Container(
                    width: 320,
                    height: 320,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: isDark ? 0.12 : 0.16),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Particules ambiantes flottantes
              ..._buildFloatingParticles(),

              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isWide ? 980 : 560),
                    child: Column(
                      children: [
                        // ── Barre supérieure glassmorphism ──────────────────
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.sm + 2,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.school_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Text(
                                'Ngenou',
                                style: context.text.titleSmall?.copyWith(
                                  color: Colors.white,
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
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.24),
                                  ),
                                ),
                                child: Text(
                                  '${_currentPage + 1}/${steps.length}',
                                  style: context.text.labelSmall?.copyWith(
                                    color: Colors.white,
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
                                        isDark
                                            ? ThemeMode.light
                                            : ThemeMode.dark,
                                      ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.28,
                                        ),
                                      ),
                                    ),
                                    child: Icon(
                                      isDark
                                          ? Icons.light_mode_rounded
                                          : Icons.dark_mode_rounded,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: _finish,
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.16,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 8,
                                  ),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.28),
                                  ),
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
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ── Carousel immersif ────────────────────────────────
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

                        // ── Indicateurs & actions du bas ─────────────────────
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
                                          width: 50,
                                          height: 50,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.18,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.button,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.30,
                                              ),
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.arrow_back_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  _NextButton(
                                    isLast: isLast,
                                    textColor: isDark
                                        ? const Color(0xFF0F172A)
                                        : step.ctaTextColor,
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
      ),
    );
  }
}

// ─── Vue d'une étape ──────────────────────────────────────────────────────────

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

    final artwork = _ImmersiveVibeArtwork(
      step: step,
      isWide: isWide,
      pulseController: pulseController,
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
              Expanded(flex: 5, child: Center(child: artwork)),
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
            artwork,
            const SizedBox(height: 26),
            copy,
          ],
        ),
      ),
    );
  }
}

// ─── Illustration immersive à halos & bulles orbitales (zéro mockup UI) ──────

class _ImmersiveVibeArtwork extends StatelessWidget {
  final _OnboardingStep step;
  final bool isWide;
  final AnimationController pulseController;

  const _ImmersiveVibeArtwork({
    required this.step,
    required this.isWide,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    final stageSize = isWide ? 310.0 : 256.0;
    final outerRing = stageSize * 0.90;
    final midRing = stageSize * 0.66;
    final centerSize = isWide ? 116.0 : 98.0;
    final orbitRadius = stageSize * 0.40;

    return AnimatedBuilder(
      animation: pulseController,
      builder: (context, _) {
        final phase = pulseController.value * 2 * math.pi;
        final breath = 1.0 + math.sin(phase) * 0.04;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: stageSize,
              height: stageSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Halo externe doux
                  Transform.scale(
                    scale: breath,
                    child: Container(
                      width: outerRing,
                      height: outerRing,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
                  // Anneau intermédiaire lumineux
                  Transform.scale(
                    scale: 1.0 + math.cos(phase) * 0.03,
                    child: Container(
                      width: midRing,
                      height: midRing,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            step.glowColor.withValues(alpha: 0.28),
                            Colors.white.withValues(alpha: 0.07),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                  // Bulles d'icônes flottantes en orbite douce
                  for (int i = 0; i < step.orbitIcons.length; i++) ...[
                    Builder(
                      builder: (_) {
                        final baseAngle =
                            (i * math.pi / 2) + (math.pi / 4);
                        final wobble = math.sin(phase + i * 1.4) * 6.0;
                        final angle = baseAngle + math.sin(phase) * 0.06;
                        final dx = math.cos(angle) * (orbitRadius + wobble);
                        final dy = math.sin(angle) * (orbitRadius - wobble);
                        final bubbleSize = isWide ? 48.0 : 42.0;
                        return Transform.translate(
                          offset: Offset(dx, dy),
                          child: Container(
                            width: bubbleSize,
                            height: bubbleSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.34),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              step.orbitIcons[i],
                              color: Colors.white,
                              size: isWide ? 22 : 19,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  // Emblème central
                  Transform.scale(
                    scale: 1.0 + math.sin(phase + 0.5) * 0.025,
                    child: Container(
                      width: centerSize,
                      height: centerSize,
                      padding: EdgeInsets.all(
                        step.illustrationKey == 'welcome' ||
                                step.illustrationKey == 'ai'
                            ? 16
                            : 0,
                      ),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.22),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.52),
                          width: 2.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: step.glowColor.withValues(alpha: 0.40),
                            blurRadius: 34,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Center(child: _buildCenterGlyph(isWide)),
                    ),
                  ),
                ],
              ),
            ),
            if (step.illustrationKey == 'welcome') ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: Text(
                  '${context.t('onboarding.pillar_learn')} • ${context.t('onboarding.pillar_understand')} • ${context.t('onboarding.pillar_master')}',
                  style: context.text.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCenterGlyph(bool isWide) {
    final size = isWide ? 52.0 : 44.0;
    if (step.illustrationKey == 'welcome') {
      return Image.asset(
        'assets/images/logo.png',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.school_rounded, size: size, color: Colors.white),
      );
    }
    if (step.illustrationKey == 'ai') {
      return Image.asset(
        'assets/images/launcher_icon.png',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.auto_awesome_rounded, size: size, color: Colors.white),
      );
    }
    return Icon(step.icon, size: size, color: Colors.white);
  }
}

// ─── Textes & badges ──────────────────────────────────────────────────────────

class _StepCopy extends StatelessWidget {
  final _OnboardingStep step;
  final bool centered;

  const _StepCopy({required this.step, required this.centered});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.30),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(step.icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  step.subtitle,
                  style: context.text.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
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
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            step.body,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: context.text.bodyLarge?.copyWith(
              color: Colors.white.withValues(alpha: 0.90),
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
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: step.glowColor,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: context.text.labelSmall?.copyWith(
                          color: Colors.white,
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
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          width: isActive ? 28 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive
                ? Colors.white
                : Colors.white.withValues(alpha: 0.36),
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
  final Color textColor;
  final VoidCallback onTap;

  const _NextButton({
    required this.isLast,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: textColor,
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
          color: textColor,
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
  final List<Color> lightGradient;
  final List<Color> darkGradient;
  final Color glowColor;
  final Color ctaTextColor;
  final String illustrationKey;
  final List<IconData> orbitIcons;
  final List<String> highlights;

  const _OnboardingStep({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.lightGradient,
    required this.darkGradient,
    required this.glowColor,
    required this.ctaTextColor,
    required this.illustrationKey,
    this.orbitIcons = const [],
    this.highlights = const [],
  });
}
