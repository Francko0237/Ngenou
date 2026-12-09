import 'package:material_ui/material_ui.dart';

/// Tokens de couleurs sémantiques et de surface exposés via `context.colors`.
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  final Color primary;
  final Color primaryContainer;
  final Color onPrimary;

  final Color background;
  final Color cardSurface;
  final Color cardSurfaceEnd;
  final Color elevatedSurface;
  final Color subtleSurface;

  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;

  final Color border;
  final Color divider;

  final Color success;
  final Color error;
  final Color warning;
  final Color info;
  final Color questionBadge;

  const AppColorTokens({
    required this.primary,
    required this.primaryContainer,
    required this.onPrimary,
    required this.background,
    required this.cardSurface,
    required this.cardSurfaceEnd,
    required this.elevatedSurface,
    required this.subtleSurface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.border,
    required this.divider,
    required this.success,
    required this.error,
    required this.warning,
    required this.info,
    required this.questionBadge,
  });

  static const Color defaultLightAccent = Color(0xFF4A90D9);
  static const Color defaultDarkAccent = Color(0xFF6C63FF);

  static AppColorTokens light([Color accent = defaultLightAccent]) =>
      AppColorTokens(
        primary: accent,
        primaryContainer: accent.withValues(alpha: 0.14),
        onPrimary: Colors.white,
        background: const Color(0xFFF6F7FB),
        cardSurface: Colors.white,
        cardSurfaceEnd: const Color(0xFFFCFDFF),
        elevatedSurface: Colors.white,
        subtleSurface: const Color(0xFFF0F2F8),
        textPrimary: const Color(0xFF101B3A),
        textSecondary: const Color(0xFF5B657E),
        textDisabled: const Color(0xFF9AA3B8),
        border: const Color(0x0D101B3A),
        divider: const Color(0x12101B3A),
        success: const Color(0xFF10B981),
        error: const Color(0xFFEF4444),
        warning: const Color(0xFFF59E0B),
        info: const Color(0xFF2563EB),
        questionBadge: const Color(0xFFD97706),
      );

  static AppColorTokens dark([Color accent = defaultDarkAccent]) =>
      AppColorTokens(
        primary: accent,
        primaryContainer: accent.withValues(alpha: 0.22),
        onPrimary: Colors.white,
        background: const Color(0xFF0B1120),
        cardSurface: const Color(0xFF131C31),
        cardSurfaceEnd: const Color(0xFF18233D),
        elevatedSurface: const Color(0xFF18233D),
        subtleSurface: const Color(0xFF1A2540),
        textPrimary: const Color(0xFFF1F5F9),
        textSecondary: const Color(0xFF94A3B8),
        textDisabled: const Color(0xFF64748B),
        border: const Color(0x1AFFFFFF),
        divider: const Color(0x14FFFFFF),
        success: const Color(0xFF34D399),
        error: const Color(0xFFF87171),
        warning: const Color(0xFFFBBF24),
        info: const Color(0xFF60A5FA),
        questionBadge: const Color(0xFFFBBF24),
      );

  @override
  AppColorTokens copyWith({
    Color? primary,
    Color? primaryContainer,
    Color? onPrimary,
    Color? background,
    Color? cardSurface,
    Color? cardSurfaceEnd,
    Color? elevatedSurface,
    Color? subtleSurface,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? border,
    Color? divider,
    Color? success,
    Color? error,
    Color? warning,
    Color? info,
    Color? questionBadge,
  }) {
    return AppColorTokens(
      primary: primary ?? this.primary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimary: onPrimary ?? this.onPrimary,
      background: background ?? this.background,
      cardSurface: cardSurface ?? this.cardSurface,
      cardSurfaceEnd: cardSurfaceEnd ?? this.cardSurfaceEnd,
      elevatedSurface: elevatedSurface ?? this.elevatedSurface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textDisabled: textDisabled ?? this.textDisabled,
      border: border ?? this.border,
      divider: divider ?? this.divider,
      success: success ?? this.success,
      error: error ?? this.error,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      questionBadge: questionBadge ?? this.questionBadge,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryContainer:
          Color.lerp(primaryContainer, other.primaryContainer, t) ??
          primaryContainer,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      background: Color.lerp(background, other.background, t) ?? background,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t) ?? cardSurface,
      cardSurfaceEnd:
          Color.lerp(cardSurfaceEnd, other.cardSurfaceEnd, t) ?? cardSurfaceEnd,
      elevatedSurface:
          Color.lerp(elevatedSurface, other.elevatedSurface, t) ??
          elevatedSurface,
      subtleSurface:
          Color.lerp(subtleSurface, other.subtleSurface, t) ?? subtleSurface,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textDisabled:
          Color.lerp(textDisabled, other.textDisabled, t) ?? textDisabled,
      border: Color.lerp(border, other.border, t) ?? border,
      divider: Color.lerp(divider, other.divider, t) ?? divider,
      success: Color.lerp(success, other.success, t) ?? success,
      error: Color.lerp(error, other.error, t) ?? error,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      info: Color.lerp(info, other.info, t) ?? info,
      questionBadge:
          Color.lerp(questionBadge, other.questionBadge, t) ?? questionBadge,
    );
  }
}

extension AppColorsContextX on BuildContext {
  AppColorTokens get colors =>
      Theme.of(this).extension<AppColorTokens>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppColorTokens.dark()
          : AppColorTokens.light());
}
