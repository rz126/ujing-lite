import 'package:flutter/widgets.dart';

@immutable
class AppPalette {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color surfaceStrong;
  final Color onStrong;
  final Color onStrongMuted;
  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color border;
  final Color borderStrong;
  final Color primary;
  final Color onPrimary;
  final Color primarySoft;
  final Color primarySoftStrong;
  final Color scrim;
  final Color overlay;
  final Color onOverlay;
  final Color skeleton;

  const AppPalette({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceStrong,
    required this.onStrong,
    required this.onStrongMuted,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.primarySoftStrong,
    required this.scrim,
    required this.overlay,
    required this.onOverlay,
    required this.skeleton,
  });

  /// Seed colour extracted from the original U净 client (#4542CE).
  static const Color seed = Color(0xFF4542CE);

  static const AppPalette light = AppPalette(
    isDark: false,
    bg: Color(0xFFF4F3EF),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEDECE7),
    surfaceStrong: Color(0xFF1A1A1C),
    onStrong: Color(0xFFF7F7F4),
    onStrongMuted: Color(0xFFA7A7AC),
    text: Color(0xFF1A1A1C),
    textSecondary: Color(0xFF6E6E73),
    textTertiary: Color(0xFFA2A29F),
    border: Color(0xFFE7E5DF),
    borderStrong: Color(0xFFD2D0C9),
    primary: Color(0xFF4542CE),
    onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0x144542CE),
    primarySoftStrong: Color(0x224542CE),
    scrim: Color(0x66101012),
    overlay: Color(0xF21A1A1C),
    onOverlay: Color(0xFFF7F7F4),
    skeleton: Color(0xFFE9E8E3),
  );

  static const AppPalette dark = AppPalette(
    isDark: true,
    bg: Color(0xFF0D0D0F),
    surface: Color(0xFF17171A),
    surfaceMuted: Color(0xFF202024),
    surfaceStrong: Color(0xFF202024),
    onStrong: Color(0xFFF5F5F3),
    onStrongMuted: Color(0xFFA0A0A6),
    text: Color(0xFFF3F3F1),
    textSecondary: Color(0xFFA3A3A9),
    textTertiary: Color(0xFF6F6F76),
    border: Color(0xFF2A2A2F),
    borderStrong: Color(0xFF3B3B42),
    primary: Color(0xFF8C89FF),
    onPrimary: Color(0xFF101024),
    primarySoft: Color(0x1F8C89FF),
    primarySoftStrong: Color(0x338C89FF),
    scrim: Color(0x99000000),
    overlay: Color(0xF2F3F3F1),
    onOverlay: Color(0xFF17171A),
    skeleton: Color(0xFF242429),
  );
}

class PaletteScope extends InheritedWidget {
  final AppPalette palette;

  const PaletteScope({super.key, required this.palette, required super.child});

  static AppPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PaletteScope>();
    return scope?.palette ?? AppPalette.light;
  }

  @override
  bool updateShouldNotify(PaletteScope oldWidget) => oldWidget.palette != palette;
}

extension PaletteContext on BuildContext {
  AppPalette get pal => PaletteScope.of(this);
}

/// Spacing scale.
class Sp {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double giant = 56;
}

/// Continuous-corner radius scale.
class Rd {
  static const double xs = 10;
  static const double sm = 14;
  static const double md = 18;
  static const double lg = 22;
  static const double xl = 26;
  static const double xxl = 32;
  static const double pill = 999;
}

class AppText {
  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static TextStyle display(Color c, {double size = 34}) =>
      TextStyle(fontSize: size, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -1.1, color: c);

  static TextStyle h1(Color c, {double size = 28}) =>
      TextStyle(fontSize: size, height: 1.18, fontWeight: FontWeight.w700, letterSpacing: -0.7, color: c);

  static TextStyle h2(Color c, {double size = 22}) =>
      TextStyle(fontSize: size, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: c);

  static TextStyle h3(Color c, {double size = 18}) =>
      TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: c);

  static TextStyle title(Color c, {double size = 16}) =>
      TextStyle(fontSize: size, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -0.1, color: c);

  static TextStyle body(Color c, {double size = 15}) =>
      TextStyle(fontSize: size, height: 1.5, fontWeight: FontWeight.w400, letterSpacing: 0, color: c);

  static TextStyle bodyStrong(Color c, {double size = 15}) =>
      TextStyle(fontSize: size, height: 1.45, fontWeight: FontWeight.w600, letterSpacing: 0, color: c);

  static TextStyle small(Color c, {double size = 13}) =>
      TextStyle(fontSize: size, height: 1.45, fontWeight: FontWeight.w400, letterSpacing: 0.05, color: c);

  static TextStyle caption(Color c, {double size = 12}) =>
      TextStyle(fontSize: size, height: 1.4, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: c);

  static TextStyle micro(Color c, {double size = 11}) =>
      TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w500, letterSpacing: 0.3, color: c);

  static TextStyle number(Color c, {double size = 24, FontWeight weight = FontWeight.w700}) => TextStyle(
        fontSize: size,
        height: 1.1,
        fontWeight: weight,
        letterSpacing: -0.6,
        color: c,
        fontFeatures: _tabular,
      );

  static TextStyle label(Color c, {double size = 12}) => TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.9,
        color: c,
      );
}
