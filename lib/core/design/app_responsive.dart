import 'package:material_ui/material_ui.dart';

/// Points de rupture uniques utilisés dans toute l'application.
abstract final class AppBreakpoints {
  static const double desktop = 1024.0;
  static const double largeDesktop = 1280.0;
  static const double feedMaxWidth = 720.0;
  static const double dialogMaxWidth = 560.0;
  static const double bottomNavMaxWidth = 560.0;
  static const double compactSidebarWidth = 76.0;
  static const double sidebarWidth = 250.0;
  static const double rightPanelWidth = 316.0;

  static bool isMobileWidth(double width) => width < desktop;
  static bool isDesktopWidth(double width) => width >= desktop;
  static bool isLargeDesktopWidth(double width) => width >= largeDesktop;
}

extension AppResponsiveContextX on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  bool get isMobile => AppBreakpoints.isMobileWidth(screenWidth);
  bool get isDesktop => AppBreakpoints.isDesktopWidth(screenWidth);
  bool get isLargeDesktop => AppBreakpoints.isLargeDesktopWidth(screenWidth);
}
