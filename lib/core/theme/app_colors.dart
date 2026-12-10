import 'package:material_ui/material_ui.dart';

/// Constantes de couleurs alignées sur les tokens du design system.
/// Utilisées dans login_page.dart et les pages pas encore migrées.
/// La source de vérité reste AppColorTokens (lib/core/design/app_colors_ext.dart).
class AppColors {
  // Accents (alignés sur AppColorTokens)
  static const Color primaryLight = Color(0xFF4A90D9);
  static const Color primaryDark = Color(0xFF6C63FF);

  // Fonds
  static const Color backgroundLight = Color(0xFFF6F7FB);
  static const Color backgroundDark = Color(0xFF0B1120);

  // Surfaces
  static const Color surfaceLight = Colors.white;
  static const Color surfaceDark = Color(0xFF131C31);
  static const Color surfaceElevatedDark = Color(0xFF18233D);

  // Textes — alignés sur AppColorTokens
  static const Color textLight = Color(0xFF101B3A);
  static const Color textDark = Color(0xFFF1F5F9);
  static const Color textSecondaryLight = Color(0xFF5B657E);
  static const Color textSecondaryDark = Color(0xFF94A3B8);

  // Sémantiques — exactement les mêmes valeurs que AppColorTokens.light/dark
  static const Color success = Color(0xFF10B981);
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF2563EB);
}
