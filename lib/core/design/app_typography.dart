import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'app_colors_ext.dart';

/// Typographie complète basée sur Poppins, accessible via `context.text`.
abstract final class AppTypography {
  /// Polices de secours emoji couleur pour éviter le rendu monochrome (ex. DejaVu Sans sur Linux).
  static const List<String> emojiFontFallback = [
    'Noto Color Emoji',
    'Apple Color Emoji',
    'Segoe UI Emoji',
  ];

  static TextTheme buildTextTheme(TextTheme base, AppColorTokens tokens) {
    return GoogleFonts.poppinsTextTheme(base)
        .copyWith(
          // Titre de page (ex. "Bonjour, Yamga")
          headlineMedium: GoogleFonts.poppins(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            height: 1.25,
            color: tokens.textPrimary,
          ),
          // Titre de section / feuille
          titleLarge: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            height: 1.3,
            color: tokens.textPrimary,
          ),
          // Titre de carte / publication
          titleMedium: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            height: 1.32,
            color: tokens.textPrimary,
          ),
          // Sous-titre / nom auteur
          titleSmall: GoogleFonts.poppins(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            height: 1.35,
            color: tokens.textPrimary,
          ),
          // Corps principal
          bodyLarge: GoogleFonts.poppins(
            fontSize: 14.2,
            fontWeight: FontWeight.w400,
            height: 1.5,
            color: tokens.textPrimary,
          ),
          // Corps secondaire
          bodyMedium: GoogleFonts.poppins(
            fontSize: 13.0,
            fontWeight: FontWeight.w400,
            height: 1.45,
            color: tokens.textSecondary,
          ),
          // Légende / métadonnées (date, "il y a 12 h")
          bodySmall: GoogleFonts.poppins(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            height: 1.35,
            color: tokens.textSecondary,
          ),
          // Bouton / pilule
          labelLarge: GoogleFonts.poppins(
            fontSize: 13.0,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: tokens.textPrimary,
          ),
          labelSmall: GoogleFonts.poppins(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: tokens.textSecondary,
          ),
        )
        .apply(
          bodyColor: tokens.textPrimary,
          displayColor: tokens.textPrimary,
          fontFamilyFallback: emojiFontFallback,
        );
  }
}

extension AppTextContextX on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;
}
