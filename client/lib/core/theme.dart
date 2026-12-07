import 'package:flutter/material.dart';

// Doriuss' look: warm ink surfaces, an ember accent, floating rounded panels,
// and a per-server/per-user gradient identity. Every colour the app uses comes
// from [Palette], so retuning the look means editing the two palettes below.

const kDisplayFont = 'SpaceGrotesk';
const kBodyFont = 'Manrope';
const kMonoFont = 'JetBrainsMono';

/// Corner radius of the floating panels (sidebar, main pane, member list).
const kPanelRadius = 18.0;

/// Gap between panels and around the window edge.
const kGutter = 8.0;

@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.canvas,
    required this.panel,
    required this.stage,
    required this.raised,
    required this.line,
    required this.text,
    required this.muted,
    required this.ember,
    required this.amber,
    required this.tide,
    required this.danger,
  });

  /// Window background, behind the panels; the server rail sits on it.
  final Color canvas;

  /// Sidebar and member list.
  final Color panel;

  /// The main pane: the brightest/most prominent surface.
  final Color stage;

  /// Hover/selected fills, inputs, chips.
  final Color raised;
  final Color line;
  final Color text;
  final Color muted;

  /// Brand accent, and the end of the brand gradient.
  final Color ember;
  final Color amber;

  /// Secondary accent: voice, "online", success.
  final Color tide;
  final Color danger;

  static const dark = Palette(
    canvas: Color(0xFF0A0C10),
    panel: Color(0xFF12151C),
    stage: Color(0xFF171B23),
    raised: Color(0xFF212633),
    line: Color(0xFF2A3040),
    text: Color(0xFFECE8E1),
    muted: Color(0xFF8E94A4),
    ember: Color(0xFFFF7A45),
    amber: Color(0xFFFFB547),
    tide: Color(0xFF3DD6C6),
    danger: Color(0xFFFF5D6C),
  );

  static const light = Palette(
    canvas: Color(0xFFE9E4DA),
    panel: Color(0xFFF4F0E9),
    stage: Color(0xFFFFFDF9),
    raised: Color(0xFFEAE4DA),
    line: Color(0xFFDCD4C6),
    text: Color(0xFF1B1D22),
    muted: Color(0xFF6A6E79),
    ember: Color(0xFFE35A24),
    amber: Color(0xFFF29A1F),
    tide: Color(0xFF0E9C8E),
    danger: Color(0xFFD63345),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  LinearGradient get brandGradient =>
      LinearGradient(colors: [ember, amber], begin: Alignment.topLeft, end: Alignment.bottomRight);

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      canvas: c(canvas, other.canvas),
      panel: c(panel, other.panel),
      stage: c(stage, other.stage),
      raised: c(raised, other.raised),
      line: c(line, other.line),
      text: c(text, other.text),
      muted: c(muted, other.muted),
      ember: c(ember, other.ember),
      amber: c(amber, other.amber),
      tide: c(tide, other.tide),
      danger: c(danger, other.danger),
    );
  }
}

/// A stable two-colour gradient for any id: the same server or user always
/// gets the same colours, on every device, with no stored setting.
LinearGradient identityGradient(String seed) {
  // FNV-1a: small, stable across runs (String.hashCode isn't guaranteed to be).
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  // Final avalanche (murmur3 fmix32), so ids that differ by one character
  // (server-1, server-2) still land on very different hues.
  hash ^= hash >> 16;
  hash = (hash * 0x85ebca6b) & 0xFFFFFFFF;
  hash ^= hash >> 13;
  hash = (hash * 0xc2b2ae35) & 0xFFFFFFFF;
  hash ^= hash >> 16;
  final hue = (hash % 360).toDouble();
  final spread = 30.0 + (hash >> 9) % 40;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      HSLColor.fromAHSL(1, hue, 0.62, 0.56).toColor(),
      HSLColor.fromAHSL(1, (hue + spread) % 360, 0.70, 0.42).toColor(),
    ],
  );
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final onEmber = brightness == Brightness.dark ? const Color(0xFF1A0D06) : Colors.white;

  final scheme = ColorScheme.fromSeed(seedColor: p.ember, brightness: brightness).copyWith(
    primary: p.ember,
    onPrimary: onEmber,
    secondary: p.tide,
    surface: p.stage,
    onSurface: p.text,
    onSurfaceVariant: p.muted,
    surfaceContainerLowest: p.canvas,
    surfaceContainerLow: p.panel,
    surfaceContainer: p.panel,
    surfaceContainerHigh: p.raised,
    surfaceContainerHighest: p.raised,
    secondaryContainer: p.raised,
    onSecondaryContainer: p.text,
    outline: p.muted,
    outlineVariant: p.line,
    error: p.danger,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: kBodyFont);
  TextStyle? display(TextStyle? s, {double? spacing}) =>
      s?.copyWith(fontFamily: kDisplayFont, fontWeight: FontWeight.w700, letterSpacing: spacing, color: p.text);
  final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);
  final textTheme = text.copyWith(
    displayLarge: display(text.displayLarge, spacing: -1.5),
    displayMedium: display(text.displayMedium, spacing: -1.2),
    displaySmall: display(text.displaySmall, spacing: -1),
    headlineLarge: display(text.headlineLarge, spacing: -0.8),
    headlineMedium: display(text.headlineMedium, spacing: -0.6),
    headlineSmall: display(text.headlineSmall, spacing: -0.4),
    titleLarge: display(text.titleLarge, spacing: -0.3),
    titleMedium: text.titleMedium?.copyWith(fontFamily: kDisplayFont, fontWeight: FontWeight.w600),
    labelSmall: text.labelSmall?.copyWith(fontFamily: kMonoFont, letterSpacing: 1.2, color: p.muted),
  );

  final rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  final buttonText = WidgetStatePropertyAll(
    TextStyle(fontFamily: kBodyFont, fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: 0.2),
  );

  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: p.canvas,
    canvasColor: p.panel,
    extensions: [p],
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.canvas,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 20),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: p.canvas),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.ember, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.danger, width: 1.6),
      ),
      labelStyle: TextStyle(color: p.muted),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(color: states.contains(WidgetState.error) ? p.danger : p.ember),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(rounded12),
        textStyle: buttonText,
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 16)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? p.raised : p.ember),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? p.muted : onEmber),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(rounded12),
        textStyle: buttonText,
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 16)),
        side: WidgetStatePropertyAll(BorderSide(color: p.line, width: 1.4)),
        foregroundColor: WidgetStatePropertyAll(p.text),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(rounded12),
        textStyle: buttonText,
        foregroundColor: WidgetStatePropertyAll(p.ember),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: buttonText,
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.ember.withValues(alpha: 0.16) : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ember : p.muted),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.stage,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: p.line),
      ),
      // Theme text styles only get their sizes when the theme is applied, so set one here.
      titleTextStyle: textTheme.headlineSmall?.copyWith(fontSize: 22, height: 1.25),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.line),
      ),
      textStyle: TextStyle(fontFamily: kBodyFont, fontWeight: FontWeight.w600, color: p.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(fontFamily: kBodyFont, fontWeight: FontWeight.w700, color: p.canvas, fontSize: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 250),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.text,
      contentTextStyle: TextStyle(fontFamily: kBodyFont, fontWeight: FontWeight.w600, color: p.canvas),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.muted,
      textColor: p.text,
      selectedColor: p.text,
      selectedTileColor: p.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.ember),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(6),
      thumbColor: WidgetStatePropertyAll(p.line),
    ),
  );
}
