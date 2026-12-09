import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const primary = Color(0xFF0E9F6E);
  static const primaryDark = Color(0xFF057A55);
  static const primarySoft = Color(0xFFDEF7EC);
  static const ink = Color(0xFF111827);
  static const inkMuted = Color(0xFF6B7280);
  static const inkSubtle = Color(0xFF9CA3AF);
  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFF5F6F8);
  static const border = Color(0xFFE5E7EB);
  static const danger = Color(0xFFE02424);
  static const dangerSoft = Color(0xFFFDE8E8);
  static const warning = Color(0xFFD97706);
  static const warningSoft = Color(0xFFFEF3C7);
  static const info = Color(0xFF1C64F2);
  static const infoSoft = Color(0xFFE1EFFE);
  static const star = Color(0xFFF59E0B);

  // Map palette
  static const mapLand = Color(0xFFF1F3EE);
  static const mapWater = Color(0xFFB9DDF7);
  static const mapPark = Color(0xFFD5EDCB);
  static const mapRoad = Color(0xFFFFFFFF);
  static const mapMajorRoad = Color(0xFFFCE7B2);
  static const mapRoute = Color(0xFF111827);
}

abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class AppShadows {
  static const panel = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, -4)),
  ];
  static const card = [
    BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4)),
  ];
}

abstract final class AppBreakpoints {
  static const double wide = 840;
  static const double panelWidth = 420;
  static const double maxContentWidth = 560;
}

abstract final class AppDurations {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const markerMove = Duration(milliseconds: 950);
}
