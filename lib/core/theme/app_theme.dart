import 'package:material_ui/material_ui.dart';
import '../design/app_theme.dart';
import 'app_colors.dart';

class AppTheme {
  /// Délègue vers [AppDesignTheme] tout en conservant la compatibilité des imports existants.
  static ThemeData buildLight(Color accent) => AppDesignTheme.buildLight(accent);
  static ThemeData buildDark(Color accent) => AppDesignTheme.buildDark(accent);

  static ThemeData get lightTheme => buildLight(AppColors.primaryLight);
  static ThemeData get darkTheme => buildDark(AppColors.primaryDark);
}
