import 'package:flutter/material.dart';

/// Rook design tokens. Dark only by design (light mode is out of scope for v1).
///
/// Surfaces step by tone, never by shadow. The four semantic colors are the
/// only saturated values in the app and each means one thing about money. The
/// category ramp is a single hue in five brightness stops. Interactive chrome
/// uses bone and outlines, so color stays reserved for the direction of money.
class RookColors extends ThemeExtension<RookColors> {
  const RookColors({
    required this.ink0,
    required this.ink1,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.lineStrong,
    required this.lineStronger,
    required this.bone,
    required this.text2,
    required this.text3,
    required this.text4,
    required this.outflow,
    required this.inflow,
    required this.uncertain,
    required this.broken,
    required this.categoryRamp,
  });

  final Color ink0, ink1, ink2, ink3;
  final Color line, lineStrong, lineStronger;
  final Color bone, text2, text3, text4;
  final Color outflow, inflow, uncertain, broken;
  final List<Color> categoryRamp;

  static const RookColors dark = RookColors(
    ink0: Color(0xFF0A0B0D),
    ink1: Color(0xFF131519),
    ink2: Color(0xFF1B1E24),
    ink3: Color(0xFF23272E),
    line: Color(0xFF1E2229),
    lineStrong: Color(0xFF2A2E36),
    lineStronger: Color(0xFF3A4048),
    bone: Color(0xFFE9E7E2),
    text2: Color(0xFF8A9099),
    text3: Color(0xFF5A6068),
    text4: Color(0xFF4A5058),
    outflow: Color(0xFFC96A4E),
    inflow: Color(0xFF4FA88B),
    uncertain: Color(0xFFD9A441),
    broken: Color(0xFFC4534E),
    categoryRamp: [
      Color(0xFFC96A4E),
      Color(0xFFB05F47),
      Color(0xFF96533F),
      Color(0xFF7C4737),
      Color(0xFF613A2E),
    ],
  );

  @override
  RookColors copyWith() => this;

  @override
  RookColors lerp(ThemeExtension<RookColors>? other, double t) => this;
}

extension RookColorsContext on BuildContext {
  RookColors get rook => Theme.of(this).extension<RookColors>()!;
}

/// A JetBrains Mono style with tabular figures, for every figure that reaches
/// the screen. Tabular is non-negotiable: proportional digits jitter a column.
TextStyle rookNum({
  double? size,
  FontWeight? weight,
  Color? color,
  double letterSpacing = 0,
}) {
  return TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

class AppTheme {
  const AppTheme._();

  static const _c = RookColors.dark;

  static ThemeData dark() {
    final scheme = const ColorScheme.dark().copyWith(
      surface: _c.ink0,
      onSurface: _c.bone,
      primary: _c.bone,
      onPrimary: _c.ink0,
      secondary: _c.bone,
      onSecondary: _c.ink0,
      // A selected segment fills with this. Left unset it falls back to
      // Material's teal, a color Rook does not have; bone matches a selected
      // filter pill.
      secondaryContainer: _c.bone,
      onSecondaryContainer: _c.ink0,
      onSurfaceVariant: _c.text2,
      outline: _c.lineStronger,
      outlineVariant: _c.lineStrong,
      surfaceContainerLowest: _c.ink0,
      surfaceContainerLow: _c.ink1,
      surfaceContainer: _c.ink2,
      surfaceContainerHigh: _c.ink3,
      surfaceContainerHighest: _c.ink3,
      error: _c.broken,
      onError: _c.bone,
    );

    final textTheme = ThemeData.dark().textTheme.apply(
          fontFamily: 'InstrumentSans',
          bodyColor: _c.bone,
          displayColor: _c.bone,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'InstrumentSans',
      colorScheme: scheme,
      scaffoldBackgroundColor: _c.ink0,
      textTheme: textTheme,
      dividerTheme: const DividerThemeData(
          color: Color(0xFF1E2229), thickness: 1, space: 1),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0A0B0D),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: const CardThemeData(
        color: Color(0xFF131519),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _c.ink2,
        hintStyle: const TextStyle(color: Color(0xFF5A6068)),
        labelStyle: const TextStyle(color: Color(0xFF8A9099)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Color(0xFF2A2E36)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Color(0xFF2A2E36)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Color(0xFF3A4048)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: _c.ink0,
        indicatorColor: _c.ink2,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            color: states.contains(WidgetState.selected) ? _c.bone : _c.text4,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? _c.bone : _c.text4,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? _c.ink0 : _c.text3),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? _c.bone : _c.ink3),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF23272E),
        contentTextStyle: TextStyle(color: Color(0xFFE9E7E2)),
        // Bone, like all chrome: the default action color is dark on this
        // ground and an Undo has to be seen.
        actionTextColor: Color(0xFFE9E7E2),
        behavior: SnackBarBehavior.floating,
      ),
      extensions: const [_c],
    );
  }
}
