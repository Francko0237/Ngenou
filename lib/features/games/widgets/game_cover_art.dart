import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/models/edu_game.dart';

/// Illustrations vectorielles uniques et symboliques pour chaque jeu éducatif.
/// Zéro dépendance externe : rendu ultra-léger en `CustomPainter`, net à toute taille.
class GameCoverArt extends StatelessWidget {
  final EduGameDefinition game;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool compact;

  const GameCoverArt({
    super.key,
    required this.game,
    this.width,
    this.height,
    this.borderRadius = 14,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(game.id, game.engine, game.color);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: palette,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CustomPaint(
          painter: _GameArtPainter(
            gameId: game.id,
            engine: game.engine,
            compact: compact,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }

  static List<Color> _paletteFor(
    String id,
    EduGameEngine engine,
    Color fallback,
  ) {
    switch (id) {
      case 'snake_primaire':
        return const [Color(0xFF059669), Color(0xFF10B981), Color(0xFF34D399)];
      case 'snake_multiples':
        return const [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF60A5FA)];
      case 'snake_relatifs':
        return const [Color(0xFF0E7490), Color(0xFF0284C7), Color(0xFF38BDF8)];
      case 'snake_powers':
        return const [Color(0xFF5B21B6), Color(0xFF7C3AED), Color(0xFFA78BFA)];
      case 'game_2048_classic':
        return const [Color(0xFF0F766E), Color(0xFF14B8A6), Color(0xFF2DD4BF)];
      case 'game_2048_units':
        return const [Color(0xFF3730A3), Color(0xFF4F46E5), Color(0xFF818CF8)];
      case 'game_2048_binary':
        return const [Color(0xFF92400E), Color(0xFFD97706), Color(0xFFFBBF24)];
      case 'wordle_primaire':
        return const [Color(0xFFBE185D), Color(0xFFEC4899), Color(0xFFF472B6)];
      case 'wordle_sciences':
        return const [Color(0xFFC2410C), Color(0xFFF97316), Color(0xFFFB923C)];
      case 'memory_tables':
        return const [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF2DD4BF)];
      case 'memory_fractions':
        return const [Color(0xFF1D4ED8), Color(0xFF3B82F6), Color(0xFF93C5FD)];
      case 'memory_elements':
        return const [Color(0xFF6D28D9), Color(0xFF8B5CF6), Color(0xFFC4B5FD)];
      case 'memory_algo':
        return const [Color(0xFF0F172A), Color(0xFF334155), Color(0xFF64748B)];
      case 'blitz_calcul_primaire':
        return const [Color(0xFF15803D), Color(0xFF22C55E), Color(0xFF86EFAC)];
      case 'blitz_college':
        return const [Color(0xFF0369A1), Color(0xFF0EA5E9), Color(0xFF7DD3FC)];
      case 'blitz_derivees_lycee':
        return const [Color(0xFF9333EA), Color(0xFFC026D3), Color(0xFFE879F9)];
      case 'blitz_logique_sup':
        return const [Color(0xFFB45309), Color(0xFFF59E0B), Color(0xFFFDE68A)];
      default:
        return [
          fallback.withValues(alpha: 0.95),
          fallback.withValues(alpha: 0.72),
        ];
    }
  }
}

class _GameArtPainter extends CustomPainter {
  final String gameId;
  final EduGameEngine engine;
  final bool compact;

  const _GameArtPainter({
    required this.gameId,
    required this.engine,
    required this.compact,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Cercles décoratifs lumineux en arrière-plan
    final glowPaint = Paint()..color = Colors.white.withValues(alpha: 0.12);
    canvas.drawCircle(Offset(w * 0.85, h * 0.2), h * 0.55, glowPaint);
    canvas.drawCircle(Offset(w * 0.12, h * 0.92), h * 0.42, glowPaint);

    // Motif discret en grille
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final step = math.max(12.0, h * 0.28);
    for (double x = step; x < w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }
    for (double y = step; y < h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    switch (engine) {
      case EduGameEngine.snakeMath:
        _paintSnake(canvas, size);
      case EduGameEngine.game2048:
        _paint2048(canvas, size);
      case EduGameEngine.wordle:
        _paintWordle(canvas, size);
      case EduGameEngine.memoryMatch:
        _paintMemory(canvas, size);
      case EduGameEngine.quickMath:
        _paintBlitz(canvas, size);
      case EduGameEngine.unknown:
        _paintFallback(canvas, size);
    }
  }

  void _paintSnake(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final s = math.min(w, h);

    // Corps sinueux du serpent
    final path = Path()
      ..moveTo(w * 0.10, h * 0.72)
      ..cubicTo(w * 0.22, h * 0.22, w * 0.38, h * 0.82, w * 0.54, h * 0.44)
      ..quadraticBezierTo(w * 0.62, h * 0.28, w * 0.70, h * 0.46);

    // Ombre douce
    canvas.drawPath(
      path.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.20
        ..strokeCap = StrokeCap.round,
    );

    // Contour corps
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF064E3B).withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.21
        ..strokeCap = StrokeCap.round,
    );

    // Corps principal vif
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.94)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.165
        ..strokeCap = StrokeCap.round,
    );

    // Écailles stylisées en pointillés
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06
        ..strokeCap = StrokeCap.round,
    );

    // Tête expressive du serpent
    final head = Offset(w * 0.70, h * 0.46);
    final headR = s * 0.13;
    canvas.drawCircle(
      head,
      headR,
      Paint()..color = Colors.white,
    );
    // Langue fourchue rouge
    final tonguePaint = Paint()
      ..color = const Color(0xFFEF4444)
      ..strokeWidth = math.max(1.4, s * 0.025)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final tStart = Offset(head.dx + headR * 0.85, head.dy);
    final tMid = Offset(tStart.dx + headR * 0.55, head.dy);
    canvas.drawLine(tStart, tMid, tonguePaint);
    canvas.drawLine(tMid, Offset(tMid.dx + headR * 0.3, head.dy - headR * 0.25), tonguePaint);
    canvas.drawLine(tMid, Offset(tMid.dx + headR * 0.3, head.dy + headR * 0.25), tonguePaint);

    // Yeux malicieux
    final eyePaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawCircle(Offset(head.dx + headR * 0.22, head.dy - headR * 0.34), headR * 0.22, eyePaint);
    canvas.drawCircle(Offset(head.dx + headR * 0.22, head.dy + headR * 0.34), headR * 0.22, eyePaint);
    canvas.drawCircle(Offset(head.dx + headR * 0.28, head.dy - headR * 0.38), headR * 0.08, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(head.dx + headR * 0.28, head.dy + headR * 0.30), headR * 0.08, Paint()..color = Colors.white);

    // Symbole mathématique unique par variante
    final badgeText = switch (gameId) {
      'snake_multiples' => '×3',
      'snake_relatifs' => '−5',
      'snake_powers' => 'x²',
      _ => '+7',
    };
    final orb = Offset(w * 0.86, h * 0.68);
    if (!compact || w > 64) {
      _drawBadge(
        canvas,
        orb,
        s * 0.21,
        badgeText,
        const Color(0xFFFDE047),
        const Color(0xFF0F172A),
      );
    }
  }

  void _paint2048(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tileS = math.min(w * 0.30, h * 0.38);
    final gap = tileS * 0.14;
    final labels = switch (gameId) {
      'game_2048_units' => const ['o', 'Ko', 'Mo', 'Go'],
      'game_2048_binary' => const ['10', '100', '10³', '0x10'],
      _ => const ['2', '4', '8', '2048'],
    };
    final tileColors = [
      Colors.white.withValues(alpha: 0.92),
      Colors.white.withValues(alpha: 0.78),
      const Color(0xFFFEF08A),
      const Color(0xFFF59E0B),
    ];
    final textColors = [
      const Color(0xFF0F172A),
      const Color(0xFF0F172A),
      const Color(0xFF78350F),
      Colors.white,
    ];

    final startX = (w - (tileS * 2 + gap)) / 2;
    final startY = (h - (tileS * 2 + gap)) / 2;

    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-0.08);
    canvas.translate(-w / 2, -h / 2);

    for (int i = 0; i < 4; i++) {
      final r = i ~/ 2;
      final c = i % 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          startX + c * (tileS + gap),
          startY + r * (tileS + gap),
          tileS,
          tileS,
        ),
        Radius.circular(tileS * 0.22),
      );
      canvas.drawRRect(
        rect.shift(const Offset(0, 2)),
        Paint()..color = Colors.black.withValues(alpha: 0.18),
      );
      canvas.drawRRect(rect, Paint()..color = tileColors[i]);
      _drawCenteredText(
        canvas,
        labels[i],
        rect.center,
        fontSize: tileS * (labels[i].length >= 4 ? 0.28 : 0.36),
        color: textColors[i],
      );
    }
    canvas.restore();
  }

  void _paintWordle(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final letters = gameId == 'wordle_sciences'
        ? const ['A', 'T', 'O', 'M']
        : const ['M', 'O', 'T', 'S'];
    const colors = [
      Color(0xFF10B981), // bien placé
      Color(0xFFF59E0B), // mauvaise place
      Color(0xFF334155), // absent
      Color(0xFF10B981), // bien placé
    ];

    final tileS = math.min(w * 0.19, h * 0.44);
    final gap = tileS * 0.16;
    final totalW = letters.length * tileS + (letters.length - 1) * gap;
    final startX = (w - totalW) / 2;
    final startY = (h - tileS) / 2 + (gameId == 'wordle_sciences' ? tileS * 0.08 : 0);

    // Orbites d'atome pour la variante Sciences
    if (gameId == 'wordle_sciences') {
      final orbitPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.save();
      canvas.translate(w * 0.5, h * 0.26);
      canvas.rotate(-0.28);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * 0.46, height: h * 0.20),
        orbitPaint,
      );
      canvas.rotate(0.56);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * 0.46, height: h * 0.20),
        orbitPaint,
      );
      canvas.drawCircle(Offset.zero, math.max(3, h * 0.05), Paint()..color = const Color(0xFFFDE047));
      canvas.restore();
    } else if (!compact) {
      // Étoiles subtiles pour Wordle École
      final starPaint = Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.9);
      canvas.drawCircle(Offset(w * 0.20, h * 0.22), 3.0, starPaint);
      canvas.drawCircle(Offset(w * 0.80, h * 0.20), 4.0, starPaint);
      canvas.drawCircle(Offset(w * 0.72, h * 0.82), 2.5, starPaint);
    }

    for (int i = 0; i < letters.length; i++) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(startX + i * (tileS + gap), startY, tileS, tileS),
        Radius.circular(tileS * 0.2),
      );
      canvas.drawRRect(
        rect.shift(const Offset(0, 2.5)),
        Paint()..color = Colors.black.withValues(alpha: 0.22),
      );
      canvas.drawRRect(rect, Paint()..color = colors[i]);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      _drawCenteredText(
        canvas,
        letters[i],
        rect.center,
        fontSize: tileS * 0.52,
        color: Colors.white,
      );
    }
  }

  void _paintMemory(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cw = math.min(w * 0.28, h * 0.56);
    final ch = cw * 1.18;
    final (leftTxt, rightTxt) = switch (gameId) {
      'memory_fractions' => ('½', '50%'),
      'memory_elements' => ('H', 'Fe'),
      'memory_algo' => ('O(1)', 'LIFO'),
      _ => ('6×7', '42'),
    };

    void drawCard(Offset center, double angle, String label, Color bg, Color fg) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: cw, height: ch),
        Radius.circular(cw * 0.22),
      );
      canvas.drawRRect(
        rect.shift(const Offset(0, 3)),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      );
      canvas.drawRRect(rect, Paint()..color = bg);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      _drawCenteredText(
        canvas,
        label,
        Offset.zero,
        fontSize: cw * (label.length >= 4 ? 0.28 : 0.36),
        color: fg,
      );
      canvas.restore();
    }

    drawCard(
      Offset(w * 0.39, h * 0.53),
      -0.16,
      leftTxt,
      Colors.white.withValues(alpha: 0.94),
      const Color(0xFF0F172A),
    );
    drawCard(
      Offset(w * 0.61, h * 0.49),
      0.14,
      rightTxt,
      const Color(0xFFFDE047),
      const Color(0xFF0F172A),
    );
  }

  void _paintBlitz(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final s = math.min(w, h);

    // Éclair central vif
    final bolt = Path()
      ..moveTo(w * 0.34, h * 0.14)
      ..lineTo(w * 0.20, h * 0.54)
      ..lineTo(w * 0.32, h * 0.54)
      ..lineTo(w * 0.26, h * 0.88)
      ..lineTo(w * 0.47, h * 0.44)
      ..lineTo(w * 0.34, h * 0.44)
      ..close();
    canvas.drawPath(
      bolt.shift(const Offset(0, 2.5)),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawPath(bolt, Paint()..color = const Color(0xFFFDE047));

    // Badge formule / vitesse unique
    final tag = switch (gameId) {
      'blitz_college' => '−12%',
      'blitz_derivees_lycee' => "f'(x)",
      'blitz_logique_sup' => '1010',
      _ => '8×9',
    };
    _drawBadge(
      canvas,
      Offset(w * 0.66, h * 0.52),
      s * 0.27,
      tag,
      Colors.white.withValues(alpha: 0.95),
      const Color(0xFF0F172A),
    );
  }

  void _paintFallback(Canvas canvas, Size size) {
    _drawBadge(
      canvas,
      Offset(size.width / 2, size.height / 2),
      math.min(size.width, size.height) * 0.30,
      '★',
      Colors.white,
      const Color(0xFF0F172A),
    );
  }

  void _drawBadge(
    Canvas canvas,
    Offset center,
    double radius,
    String text,
    Color bg,
    Color fg,
  ) {
    canvas.drawCircle(
      center.translate(0, 2),
      radius,
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawCircle(center, radius, Paint()..color = bg);
    _drawCenteredText(
      canvas,
      text,
      center,
      fontSize: radius * 0.82,
      color: fg,
    );
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center, {
    required double fontSize,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: color,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _GameArtPainter oldDelegate) =>
      oldDelegate.gameId != gameId ||
      oldDelegate.engine != engine ||
      oldDelegate.compact != compact;
}
