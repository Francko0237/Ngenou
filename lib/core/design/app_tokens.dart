import 'package:material_ui/material_ui.dart';

/// Espacements standardisés sur une grille de 4/8 px.
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double cardPadding = 18.0;
}

/// Rayons d'arrondi standardisés.
abstract final class AppRadius {
  static const double sm = 8.0;
  static const double chip = 12.0;
  static const double button = 14.0;
  static const double input = 14.0;
  static const double bubble = 16.0;
  static const double card = 20.0;
  static const double sheet = 24.0;
  static const double pill = 999.0;
}

/// Durées d'animation légères et homogènes.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 240);
  static const Duration shimmer = Duration(milliseconds: 1100);
}

/// Ombres diffuses pour le mode clair et les dialogues desktop.
abstract final class AppShadows {
  static List<BoxShadow> cardLight({bool hovered = false}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: hovered ? 0.085 : 0.05),
      blurRadius: hovered ? 22 : 16,
      offset: Offset(0, hovered ? 8 : 5),
    ),
  ];

  static List<BoxShadow> cardDarkHover(Color accent) => [
    BoxShadow(
      color: accent.withValues(alpha: 0.08),
      blurRadius: 20,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> desktopDialog({required bool isDark}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
      blurRadius: 28,
      offset: const Offset(0, 12),
    ),
  ];

  static List<BoxShadow> bottomNav({required bool isDark}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.06),
      blurRadius: 18,
      offset: const Offset(0, -4),
    ),
  ];
}
