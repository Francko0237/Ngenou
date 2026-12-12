import 'package:material_ui/material_ui.dart';

/// Palette de marque réservée aux surfaces illustratives (onboarding, écrans de
/// bienvenue). Ces couleurs ne dépendent pas du thème : elles sont pensées pour
/// être posées sur un dégradé de marque ou une pastille claire.
abstract final class AppBrandPalette {
  // ── Dégradés par étape d'onboarding ────────────────────────────────────────
  static const List<Color> welcomeGradient = [
    Color(0xFF4F46E5),
    Color(0xFF06B6D4),
  ];
  static const Color welcomeAccent = Color(0xFF4F46E5);

  static const List<Color> coursGradient = [
    Color(0xFF0EA5E9),
    Color(0xFF2563EB),
  ];
  static const Color coursAccent = Color(0xFF0EA5E9);

  static const List<Color> aiGradient = [
    Color(0xFF7C3AED),
    Color(0xFFEC4899),
  ];
  static const Color aiAccent = Color(0xFF7C3AED);

  static const List<Color> progressionGradient = [
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
  ];
  static const Color progressionAccent = Color(0xFFF59E0B);

  static const List<Color> launchGradient = [
    Color(0xFF10B981),
    Color(0xFF0284C7),
  ];
  static const Color launchAccent = Color(0xFF10B981);

  // ── Contenu posé sur un dégradé de marque ──────────────────────────────────
  /// Texte et icônes pleins sur dégradé.
  static const Color onGradient = Colors.white;

  /// Texte et icônes secondaires sur dégradé.
  static const Color onGradientMuted = Color(0xB3FFFFFF);

  // ── Contenu posé sur une pastille claire ───────────────────────────────────
  /// Texte sombre sur fond clair (boutons et bulles des illustrations).
  static const Color onLightSurface = Color(0xFF1E293B);

  // ── Accents d'illustration ─────────────────────────────────────────────────
  static const Color illustrationSuccess = Color(0xFF4ADE80);
  static const Color illustrationStreak = Color(0xFFEF4444);
  static const Color illustrationMastery = Color(0xFF10B981);

  /// Ombre portée des visuels de marque.
  static const Color shadow = Colors.black;
}
