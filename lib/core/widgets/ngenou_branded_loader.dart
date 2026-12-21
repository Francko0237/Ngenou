import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/design_system.dart';

/// Signature discrète de la marque Ngenou pour les écrans d'attente et de génération.
class NgenouBrandSignature extends StatelessWidget {
  final String label;
  final Color? accentColor;
  final bool compact;

  const NgenouBrandSignature({
    super.key,
    required this.label,
    this.accentColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = accentColor ?? c.primary;
    final iconSize = compact ? 16.0 : 20.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: c.border),
        boxShadow: Theme.of(context).brightness == Brightness.dark
            ? null
            : AppShadows.cardLight(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/launcher_icon.png',
            width: iconSize,
            height: iconSize,
            cacheWidth: 96,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.auto_awesome_rounded,
              size: iconSize,
              color: accent,
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (compact ? context.text.labelSmall : context.text.labelMedium)
                  ?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Médaillon animé officiel Ngenou avec anneaux orbitaux, halo ambiant
/// et badge de contexte optionnel (icône ou widget animé).
class NgenouBrandMedallion extends StatefulWidget {
  final double size;
  final Color? accentColor;
  final IconData? badgeIcon;
  final Widget? badgeChild;
  final bool completed;
  final VoidCallback? onTap;

  const NgenouBrandMedallion({
    super.key,
    this.size = 124,
    this.accentColor,
    this.badgeIcon,
    this.badgeChild,
    this.completed = false,
    this.onTap,
  });

  @override
  State<NgenouBrandMedallion> createState() => _NgenouBrandMedallionState();
}

class _NgenouBrandMedallionState extends State<NgenouBrandMedallion>
    with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;

  static const Color _ngenouGold = Color(0xFFE5A93C);

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _pulseScale = Tween<double>(begin: 0.97, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = widget.completed
        ? c.success
        : (widget.accentColor ?? c.primary);
    final size = widget.size;
    final outerSize = size * 1.24;
    final showBadge =
        widget.completed || widget.badgeIcon != null || widget.badgeChild != null;
    final badgeSize = size * 0.30;

    final medallion = SizedBox(
      width: outerSize,
      height: outerSize,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Halo ambiant doux
          Container(
            width: size * 1.08,
            height: size * 1.08,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  accent.withValues(alpha: isDark ? 0.22 : 0.14),
                  accent.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),

          // Anneaux orbitaux animés
          AnimatedBuilder(
            animation: _orbitController,
            builder: (context, _) {
              return CustomPaint(
                size: Size.square(outerSize),
                painter: _NgenouOrbitalPainter(
                  progress: _orbitController.value,
                  primaryColor: accent,
                  secondaryColor: widget.completed ? c.success : _ngenouGold,
                  trackColor: c.border.withValues(alpha: isDark ? 0.7 : 0.85),
                  completed: widget.completed,
                ),
              );
            },
          ),

          // Médaillon central respirant avec le logo Ngenou
          ScaleTransition(
            scale: _pulseScale,
            child: Container(
              width: size * 0.84,
              height: size * 0.84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.cardSurface,
                border: Border.all(
                  color: accent.withValues(alpha: 0.35),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: isDark ? 0.26 : 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Center(
                child: Image.asset(
                  'assets/images/launcher_icon.png',
                  width: size * 0.56,
                  height: size * 0.56,
                  cacheWidth: 256,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.psychology_rounded,
                    size: size * 0.44,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),

          // Badge flottant de contexte en bas à droite
          if (showBadge)
            Positioned(
              right: (outerSize - size * 0.84) / 2 - badgeSize * 0.10,
              bottom: (outerSize - size * 0.84) / 2 - badgeSize * 0.06,
              child: AnimatedContainer(
                duration: AppDurations.normal,
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                  border: Border.all(color: c.cardSurface, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.35 : 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: widget.completed
                      ? Icon(
                          Icons.check_rounded,
                          size: badgeSize * 0.56,
                          color: Colors.white,
                        )
                      : (widget.badgeChild ??
                            Icon(
                              widget.badgeIcon,
                              size: badgeSize * 0.52,
                              color: Colors.white,
                            )),
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.onTap == null) return medallion;
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: medallion,
    );
  }
}

class _NgenouOrbitalPainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color secondaryColor;
  final Color trackColor;
  final bool completed;

  _NgenouOrbitalPainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
    required this.trackColor,
    required this.completed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Piste de fond fine
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, radius, trackPaint);

    if (completed) {
      final donePaint = Paint()
        ..color = primaryColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(center, radius, donePaint);
      return;
    }

    final angle = progress * math.pi * 2;

    // Arc orbital principal
    const primarySweep = math.pi * 0.58;
    final primaryStart = angle - math.pi / 2;
    final primaryPaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, primaryStart, primarySweep, false, primaryPaint);

    // Point lumineux à la tête de l'arc principal
    final primaryHeadAngle = primaryStart + primarySweep;
    final primaryHead = Offset(
      center.dx + radius * math.cos(primaryHeadAngle),
      center.dy + radius * math.sin(primaryHeadAngle),
    );
    canvas.drawCircle(
      primaryHead,
      3.8,
      Paint()..color = primaryColor,
    );

    // Arc orbital complémentaire (or Ngenou)
    const secondarySweep = math.pi * 0.28;
    final secondaryStart = primaryStart + math.pi;
    final secondaryPaint = Paint()
      ..color = secondaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, secondaryStart, secondarySweep, false, secondaryPaint);

    // Point lumineux à la tête de l'arc doré
    final secondaryHeadAngle = secondaryStart + secondarySweep;
    final secondaryHead = Offset(
      center.dx + radius * math.cos(secondaryHeadAngle),
      center.dy + radius * math.sin(secondaryHeadAngle),
    );
    canvas.drawCircle(
      secondaryHead,
      3.0,
      Paint()..color = secondaryColor,
    );
  }

  @override
  bool shouldRepaint(covariant _NgenouOrbitalPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.completed != completed;
}

/// Barre de progression fluide Ngenou (déterminée ou indéterminée avec reflet doré).
class NgenouShimmerProgressBar extends StatefulWidget {
  final double? value;
  final Color? color;
  final double height;

  const NgenouShimmerProgressBar({
    super.key,
    this.value,
    this.color,
    this.height = 6,
  });

  @override
  State<NgenouShimmerProgressBar> createState() =>
      _NgenouShimmerProgressBarState();
}

class _NgenouShimmerProgressBarState extends State<NgenouShimmerProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;
  static const Color _ngenouGold = Color(0xFFE5A93C);

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final baseColor = widget.color ?? c.primary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: widget.height,
        width: double.infinity,
        color: c.subtleSurface,
        child: widget.value != null
            ? TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: 0,
                  end: widget.value!.clamp(0.0, 1.0),
                ),
                duration: AppDurations.slow,
                curve: Curves.easeOutCubic,
                builder: (context, progress, _) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      heightFactor: 1.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          gradient: LinearGradient(
                            colors: [
                              baseColor,
                              Color.lerp(baseColor, _ngenouGold, 0.25) ??
                                  baseColor,
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final segmentWidth = math.max(width * 0.42, 72.0);
                  return AnimatedBuilder(
                    animation: _shimmerCtrl,
                    builder: (context, _) {
                      final travel = width + segmentWidth;
                      final left = (_shimmerCtrl.value * travel) - segmentWidth;
                      return Stack(
                        children: [
                          Positioned(
                            left: left,
                            top: 0,
                            bottom: 0,
                            width: segmentWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                gradient: LinearGradient(
                                  colors: [
                                    baseColor.withValues(alpha: 0.08),
                                    baseColor,
                                    Color.lerp(baseColor, _ngenouGold, 0.45) ??
                                        baseColor,
                                    baseColor,
                                    baseColor.withValues(alpha: 0.08),
                                  ],
                                  stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
