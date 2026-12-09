import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Tokens de design centralisés de Ngenou (couleurs, rayons, espacements)
/// accessibles via `context.ngenouTokens`.
class NgenouDesignTokens extends ThemeExtension<NgenouDesignTokens> {
  final Color accent;
  final Color accentContainer;
  final Color cardSurface;
  final Color cardSurfaceEnd;
  final Color cardBorder;
  final Color subtleSurface;
  final Color mutedText;
  final Color questionColor;
  final Color discoveryColor;
  final Color creationColor;
  final double cardRadius;
  final double chipRadius;
  final double buttonRadius;
  final double cardPadding;
  final double sectionSpacing;

  const NgenouDesignTokens({
    required this.accent,
    required this.accentContainer,
    required this.cardSurface,
    required this.cardSurfaceEnd,
    required this.cardBorder,
    required this.subtleSurface,
    required this.mutedText,
    required this.questionColor,
    required this.discoveryColor,
    required this.creationColor,
    this.cardRadius = 20.0,
    this.chipRadius = 12.0,
    this.buttonRadius = 14.0,
    this.cardPadding = 18.0,
    this.sectionSpacing = 16.0,
  });

  static const NgenouDesignTokens light = NgenouDesignTokens(
    accent: AppColors.primaryLight,
    accentContainer: Color(0x1F4A90D9),
    cardSurface: AppColors.surfaceLight,
    cardSurfaceEnd: Color(0xFFFCFDFF),
    cardBorder: Color(0x0D101B3A),
    subtleSurface: Color(0xFFF0F2F8),
    mutedText: AppColors.textSecondaryLight,
    questionColor: Color(0xFF5B5CE6),
    discoveryColor: Color(0xFF2563EB),
    creationColor: Color(0xFF059669),
  );

  static const NgenouDesignTokens dark = NgenouDesignTokens(
    accent: AppColors.primaryDark,
    accentContainer: Color(0x2E6C63FF),
    cardSurface: AppColors.surfaceDark,
    cardSurfaceEnd: AppColors.surfaceElevatedDark,
    cardBorder: Color(0x1AFFFFFF),
    subtleSurface: Color(0xFF1A2540),
    mutedText: AppColors.textSecondaryDark,
    questionColor: Color(0xFF818CF8),
    discoveryColor: Color(0xFF60A5FA),
    creationColor: Color(0xFF34D399),
  );

  @override
  NgenouDesignTokens copyWith({
    Color? accent,
    Color? accentContainer,
    Color? cardSurface,
    Color? cardSurfaceEnd,
    Color? cardBorder,
    Color? subtleSurface,
    Color? mutedText,
    Color? questionColor,
    Color? discoveryColor,
    Color? creationColor,
    double? cardRadius,
    double? chipRadius,
    double? buttonRadius,
    double? cardPadding,
    double? sectionSpacing,
  }) {
    return NgenouDesignTokens(
      accent: accent ?? this.accent,
      accentContainer: accentContainer ?? this.accentContainer,
      cardSurface: cardSurface ?? this.cardSurface,
      cardSurfaceEnd: cardSurfaceEnd ?? this.cardSurfaceEnd,
      cardBorder: cardBorder ?? this.cardBorder,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      mutedText: mutedText ?? this.mutedText,
      questionColor: questionColor ?? this.questionColor,
      discoveryColor: discoveryColor ?? this.discoveryColor,
      creationColor: creationColor ?? this.creationColor,
      cardRadius: cardRadius ?? this.cardRadius,
      chipRadius: chipRadius ?? this.chipRadius,
      buttonRadius: buttonRadius ?? this.buttonRadius,
      cardPadding: cardPadding ?? this.cardPadding,
      sectionSpacing: sectionSpacing ?? this.sectionSpacing,
    );
  }

  @override
  NgenouDesignTokens lerp(ThemeExtension<NgenouDesignTokens>? other, double t) {
    if (other is! NgenouDesignTokens) return this;
    return NgenouDesignTokens(
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentContainer:
          Color.lerp(accentContainer, other.accentContainer, t) ??
          accentContainer,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t) ?? cardSurface,
      cardSurfaceEnd:
          Color.lerp(cardSurfaceEnd, other.cardSurfaceEnd, t) ?? cardSurfaceEnd,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      subtleSurface:
          Color.lerp(subtleSurface, other.subtleSurface, t) ?? subtleSurface,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
      questionColor:
          Color.lerp(questionColor, other.questionColor, t) ?? questionColor,
      discoveryColor:
          Color.lerp(discoveryColor, other.discoveryColor, t) ?? discoveryColor,
      creationColor:
          Color.lerp(creationColor, other.creationColor, t) ?? creationColor,
      cardRadius: cardRadius,
      chipRadius: chipRadius,
      buttonRadius: buttonRadius,
      cardPadding: cardPadding,
      sectionSpacing: sectionSpacing,
    );
  }
}

extension NgenouThemeContextX on BuildContext {
  NgenouDesignTokens get ngenouTokens =>
      Theme.of(this).extension<NgenouDesignTokens>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? NgenouDesignTokens.dark
          : NgenouDesignTokens.light);
}
