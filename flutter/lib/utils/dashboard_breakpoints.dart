import 'package:flutter/material.dart';

class DashboardBreakpoints {
  static const double desktopLarge = 1400;
  static const double desktopMedium = 1100;
  static const double tablet = 800;

  static bool isDesktopLarge(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopLarge;

  static bool isDesktopMedium(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopMedium &&
      MediaQuery.of(context).size.width < desktopLarge;

  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= tablet &&
      MediaQuery.of(context).size.width < desktopMedium;

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < tablet;

  /// Returns recommended KPI card columns based on width
  static int getKpiColumnCount(double width) {
    if (width >= desktopLarge) return 4;
    if (width >= desktopMedium) return 3;
    if (width >= tablet) return 2;
    return 1;
  }

  /// Returns recommended chart columns based on width
  static int getChartColumnCount(double width) {
    if (width >= desktopMedium) return 2;
    return 1;
  }

  /// Returns responsive page horizontal padding
  static double getPagePadding(double width) {
    if (width >= desktopLarge) return 24.0;
    if (width >= tablet) return 16.0;
    return 12.0;
  }
}
