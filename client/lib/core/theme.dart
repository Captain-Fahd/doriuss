import 'package:flutter/material.dart';

// Doriuss looks like an iPad app on the desktop: neutral system greys, white
// (or black) content, hairline separators, Inter set on an iOS-like scale, and
// continuous (superellipse) corners. One tint, ember, marks the primary action
// and the send button. The one rich object is the invite pass, which takes the
// server's own colour.
//
// Every colour comes from [Palette]; every spacing value is on the 4px grid.

const kFont = 'Inter';

/// Only for invite codes, where telling 0 from O matters.
const kMono = 'JetBrainsMono';

/// Tabular figures for times and counts, so they don't shift as they change.
const kTabular = [FontFeature.tabularFigures()];

/// One easing curve and two durations for every transition in the app.
const kEase = Cubic(0.22, 1, 0.36, 1);
const kFast = Duration(milliseconds: 150);
const kEnter = Duration(milliseconds: 300);

/// Radii: keycap 6, row 8, control 10, tile 12, card 16, dialog 18.
const kRadiusKey = 6.0;
const kRadiusRow = 8.0;
const kRadiusControl = 10.0;
const kRadiusTile = 12.0;
const kRadiusCard = 16.0;
const kRadiusDialog = 18.0;

/// iOS-style continuous corners.
RoundedSuperellipseBorder continuous(double radius, [BorderSide side = BorderSide.none]) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius), side: side);

@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.deep,
    required this.page,
    required this.card,
    required this.raised,
    required this.fill,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.positive,
    required this.negative,
    required this.shadow,
  });

  /// Rail, sidebar, member list, and grouped lists on the page (iOS grouped background).
  final Color deep;

  /// The main pane: white, or black in dark mode.
  final Color page;

  /// Dialogs, menus, popovers.
  final Color card;

  /// Selected rows, grey buttons, keycaps.
  final Color raised;

  /// Text fields and the composer: a translucent grey that works on every surface.
  final Color fill;

  final Color text;
  final Color secondary;
  final Color muted;

  final Color accent;
  final Color onAccent;

  /// The accent when it is used as ink (icons, links) on [page] or [deep].
  final Color accentInk;

  final Color positive;
  final Color negative;

  /// Neutral shadow for the few things that float (menus, the invite pass).
  final Color shadow;

  /// Separators: primary text at 10%.
  Color get hairline => text.withValues(alpha: 0.10);

  static const dark = Palette(
    deep: Color(0xFF1C1C1E),
    page: Color(0xFF000000),
    card: Color(0xFF2C2C2E),
    raised: Color(0xFF2C2C2E),
    fill: Color(0x3D767680),
    text: Color(0xFFF5F5F7),
    secondary: Color(0xFFA1A1A6),
    muted: Color(0xFF7C7C82),
    accent: Color(0xFFF27A45),
    onAccent: Color(0xFF1A0D06),
    accentInk: Color(0xFFF59164),
    positive: Color(0xFF30D158),
    negative: Color(0xFFFF453A),
    shadow: Color(0x99000000),
  );

  static const light = Palette(
    deep: Color(0xFFF2F2F7),
    page: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    raised: Color(0xFFE5E5EA),
    fill: Color(0x1F767680),
    text: Color(0xFF1C1C1E),
    secondary: Color(0xFF636366),
    muted: Color(0xFF8A8A8E),
    accent: Color(0xFFC4501F),
    onAccent: Color(0xFFFFFFFF),
    accentInk: Color(0xFFB0451A),
    positive: Color(0xFF34C759),
    negative: Color(0xFFE0352B),
    shadow: Color(0x24000000),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      deep: c(deep, other.deep),
      page: c(page, other.page),
      card: c(card, other.card),
      raised: c(raised, other.raised),
      fill: c(fill, other.fill),
      text: c(text, other.text),
      secondary: c(secondary, other.secondary),
      muted: c(muted, other.muted),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentInk: c(accentInk, other.accentInk),
      positive: c(positive, other.positive),
      negative: c(negative, other.negative),
      shadow: c(shadow, other.shadow),
    );
  }
}

/// Flat, muted identity colours for servers and people without a picture.
/// Dark enough for white initials in both themes.
const _identityColors = [
  Color(0xFF9C553A), // clay
  Color(0xFF8C6A28), // ochre
  Color(0xFF5F6D33), // olive
  Color(0xFF3B6E53), // moss
  Color(0xFF2F6F70), // teal
  Color(0xFF46648A), // slate
  Color(0xFF6F4A6C), // plum
  Color(0xFF8E4A58), // rose
];

/// The same id always gets the same colour, on every device, with nothing stored.
Color identityColor(String seed) {
  // FNV-1a, then a murmur3 finaliser so ids one character apart still differ.
  var h = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    h = ((h ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  h ^= h >> 16;
  h = (h * 0x85ebca6b) & 0xFFFFFFFF;
  h ^= h >> 13;
  return _identityColors[h % _identityColors.length];
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final p = dark ? Palette.dark : Palette.light;

  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.secondary,
    surface: p.page,
    onSurface: p.text,
    onSurfaceVariant: p.secondary,
    surfaceContainerLowest: p.deep,
    surfaceContainerLow: p.deep,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.raised,
    secondaryContainer: p.raised,
    onSecondaryContainer: p.text,
    outline: p.muted,
    outlineVariant: p.hairline,
    error: p.negative,
  );

  // Sizes are set explicitly: styles copied into component themes don't get
  // Material's default geometry. Large text tracks slightly tighter, like SF Display.
  TextStyle style(double size, double height, FontWeight weight, Color color, [double spacing = 0]) => TextStyle(
    fontFamily: kFont,
    fontSize: size,
    height: height / size,
    fontWeight: weight,
    color: color,
    letterSpacing: spacing,
  );
  const w4 = FontWeight.w400, w5 = FontWeight.w500, w6 = FontWeight.w600;

  // An iOS-like scale, one step smaller for a desktop window:
  // large title 34, title 28/20, headline 15 semibold, body 15, footnote 13, caption 12.
  final textTheme = TextTheme(
    displaySmall: style(34, 40, w6, p.text, -0.7),
    headlineMedium: style(28, 34, w6, p.text, -0.5),
    titleLarge: style(20, 26, w6, p.text, -0.2),
    titleMedium: style(15, 20, w6, p.text),
    titleSmall: style(15, 20, w6, p.text),
    bodyLarge: style(15, 22, w4, p.text),
    bodyMedium: style(14, 20, w4, p.text),
    bodySmall: style(13, 18, w4, p.secondary),
    labelLarge: style(15, 20, w5, p.text),
    labelMedium: style(13, 16, w5, p.secondary),
    labelSmall: style(13, 16, w6, p.secondary),
  );

  final control = continuous(kRadiusControl);
  const buttonSize = WidgetStatePropertyAll(Size(0, 36));
  const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16));
  final buttonText = WidgetStatePropertyAll(style(15, 20, w5, p.text));
  OutlineInputBorder field([Color color = Colors.transparent, double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(kRadiusControl),
    borderSide: color == Colors.transparent ? BorderSide.none : BorderSide(color: color, width: width),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kFont,
    textTheme: textTheme,
    extensions: [p],
    scaffoldBackgroundColor: p.page,
    canvasColor: p.deep,
    splashFactory: NoSplash.splashFactory,
    hoverColor: p.text.withValues(alpha: 0.04),
    focusColor: p.text.withValues(alpha: 0.08),
    highlightColor: p.text.withValues(alpha: 0.06),
    dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.secondary, size: 18),
    appBarTheme: AppBarTheme(
      backgroundColor: p.deep,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleMedium,
      shape: Border(bottom: BorderSide(color: p.hairline)),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: p.deep, surfaceTintColor: Colors.transparent),
    // Filled, borderless fields like iOS. Focus shows as a quiet ring for keyboard users.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.fill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: field(),
      enabledBorder: field(),
      focusedBorder: field(p.text.withValues(alpha: 0.24)),
      errorBorder: field(p.negative.withValues(alpha: 0.6)),
      focusedErrorBorder: field(p.negative),
      hintStyle: style(15, 20, w4, p.muted),
      labelStyle: style(15, 20, w4, p.muted),
      floatingLabelStyle: style(13, 16, w5, p.secondary),
      helperStyle: style(12, 16, w4, p.muted),
      errorStyle: style(12, 16, w4, p.negative),
      counterStyle: style(12, 16, w4, p.muted),
      prefixIconColor: p.muted,
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: p.accent.withValues(alpha: 0.28)),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: WidgetStatePropertyAll(control),
        textStyle: buttonText,
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return p.raised;
          if (s.contains(WidgetState.pressed)) return Color.lerp(p.accent, p.page, 0.2);
          if (s.contains(WidgetState.hovered)) return Color.lerp(p.accent, p.text, 0.08);
          return p.accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? p.muted : p.onAccent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    // The iOS "gray" button: a quiet fill, no border.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: WidgetStatePropertyAll(control),
        textStyle: buttonText,
        side: const WidgetStatePropertyAll(BorderSide.none),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.hovered) || s.contains(WidgetState.pressed)) return Color.lerp(p.fill, p.text, 0.06);
          return p.fill;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? p.muted : p.text),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
        shape: WidgetStatePropertyAll(control),
        textStyle: buttonText,
        foregroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return p.muted;
          return s.contains(WidgetState.hovered) ? p.text : p.secondary;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        iconSize: const WidgetStatePropertyAll(16),
        minimumSize: const WidgetStatePropertyAll(Size(32, 32)),
        fixedSize: const WidgetStatePropertyAll(Size(32, 32)),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(continuous(kRadiusRow)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) ? p.text : p.secondary),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) ? p.fill : Colors.transparent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    // iOS segmented control: a grey track, the selected segment raised onto it.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        textStyle: WidgetStatePropertyAll(style(13, 16, w5, p.text)),
        shape: WidgetStatePropertyAll(continuous(kRadiusRow)),
        side: const WidgetStatePropertyAll(BorderSide.none),
        iconSize: const WidgetStatePropertyAll(16),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? (dark ? const Color(0xFF636366) : p.page) : p.fill,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.text : p.secondary,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      selectedIcon: const SizedBox.shrink(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: continuous(kRadiusDialog, dark ? BorderSide(color: p.hairline) : BorderSide.none),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.secondary),
      barrierColor: Colors.black.withValues(alpha: dark ? 0.6 : 0.25),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: p.shadow,
      menuPadding: const EdgeInsets.all(4),
      shape: continuous(kRadiusTile, dark ? BorderSide(color: p.hairline) : BorderSide.none),
      textStyle: textTheme.bodyMedium,
      labelTextStyle: WidgetStatePropertyAll(textTheme.bodyMedium),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(color: dark ? p.raised : p.text, shape: continuous(kRadiusRow)),
      textStyle: style(12, 16, w5, dark ? p.text : p.page),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? p.raised : p.text,
      elevation: 0,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: dark ? p.text : p.page),
      shape: continuous(kRadiusTile),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.muted, strokeWidth: 2),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(2),
      thumbColor: WidgetStatePropertyAll(p.text.withValues(alpha: 0.2)),
    ),
  );
}
