import 'package:flutter/material.dart';

// Doriuss, "a radio room at night": near-grey warm neutrals, one ember accent
// used rarely (primary actions, focus, the invite card's postmark), and paper
// for the one object people hand each other, the invite.
//
// Every colour comes from [Palette]; every spacing value is on the 4px grid.

const kFont = 'InstrumentSans';
const kMono = 'JetBrainsMono';

/// One easing curve and two durations for every transition in the app.
const kEase = Cubic(0.22, 1, 0.36, 1);
const kFast = Duration(milliseconds: 150);
const kEnter = Duration(milliseconds: 300);

/// Radii: keycap 4, row 6, control 8, tile 10, card 14, dialog 16.
const kRadiusRow = 6.0;
const kRadiusControl = 8.0;
const kRadiusTile = 10.0;
const kRadiusCard = 14.0;
const kRadiusDialog = 16.0;

@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.deep,
    required this.page,
    required this.card,
    required this.raised,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.positive,
    required this.negative,
    required this.paper,
    required this.paperInk,
    required this.paperMuted,
    required this.shadow,
  });

  /// Rail, sidebar and member list.
  final Color deep;

  /// The main pane.
  final Color page;

  /// Dialogs, menus.
  final Color card;

  /// Selected rows, inputs, secondary buttons.
  final Color raised;

  final Color text;
  final Color secondary;
  final Color muted;

  final Color accent;
  final Color onAccent;

  /// The accent when it is used as text on [page]: darker on light themes for contrast.
  final Color accentInk;

  final Color positive;
  final Color negative;

  /// The invite card is paper in both themes.
  final Color paper;
  final Color paperInk;
  final Color paperMuted;

  /// Neutral shadow for the few things that float (the invite card, menus).
  final Color shadow;

  /// Borders: primary text at 8%.
  Color get hairline => text.withValues(alpha: 0.08);

  static const dark = Palette(
    deep: Color(0xFF12110F),
    page: Color(0xFF161513),
    card: Color(0xFF1C1A18),
    raised: Color(0xFF262421),
    text: Color(0xFFEFE9DE),
    secondary: Color(0xFFAAA398),
    muted: Color(0xFF8A847A),
    accent: Color(0xFFF27A45),
    onAccent: Color(0xFF1A0D06),
    accentInk: Color(0xFFF59164),
    positive: Color(0xFF4CC38A),
    negative: Color(0xFFE5484D),
    paper: Color(0xFFEFE6D3),
    paperInk: Color(0xFF2A241C),
    paperMuted: Color(0xFF6E6352),
    shadow: Color(0x99000000),
  );

  static const light = Palette(
    deep: Color(0xFFF2EEE6),
    page: Color(0xFFFAF8F3),
    card: Color(0xFFFDFBF7),
    raised: Color(0xFFEBE5DA),
    text: Color(0xFF1F1B16),
    secondary: Color(0xFF5E554A),
    muted: Color(0xFF7B7266),
    accent: Color(0xFFC4501F),
    onAccent: Color(0xFFFFFFFF),
    accentInk: Color(0xFFB0451A),
    positive: Color(0xFF16A34A),
    negative: Color(0xFFDC2626),
    paper: Color(0xFFF3EBDA),
    paperInk: Color(0xFF2A241C),
    paperMuted: Color(0xFF6E6352),
    shadow: Color(0x2E3B2A14),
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
      text: c(text, other.text),
      secondary: c(secondary, other.secondary),
      muted: c(muted, other.muted),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentInk: c(accentInk, other.accentInk),
      positive: c(positive, other.positive),
      negative: c(negative, other.negative),
      paper: c(paper, other.paper),
      paperInk: c(paperInk, other.paperInk),
      paperMuted: c(paperMuted, other.paperMuted),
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
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;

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
  // Material's default geometry.
  TextStyle style(double size, double height, FontWeight weight, Color color, [double spacing = 0]) => TextStyle(
    fontFamily: kFont,
    fontSize: size,
    height: height / size,
    fontWeight: weight,
    color: color,
    letterSpacing: spacing,
  );
  const w4 = FontWeight.w400, w5 = FontWeight.w500;

  final textTheme = TextTheme(
    displaySmall: style(40, 44, w5, p.text, -0.8),
    headlineMedium: style(28, 32, w5, p.text, -0.3),
    titleLarge: style(18, 24, w5, p.text),
    titleMedium: style(15, 20, w5, p.text),
    bodyLarge: style(15, 22, w4, p.text),
    bodyMedium: style(14, 20, w4, p.text),
    bodySmall: style(13, 20, w4, p.secondary),
    labelLarge: style(14, 20, w5, p.text),
    labelMedium: style(13, 16, w5, p.secondary),
    labelSmall: style(12, 16, w5, p.secondary),
  );

  final control = RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadiusControl));
  const buttonSize = WidgetStatePropertyAll(Size(0, 40));
  const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16));
  final buttonText = WidgetStatePropertyAll(style(14, 20, w5, p.text));
  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(kRadiusControl),
    borderSide: BorderSide(color: color, width: width),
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
    focusColor: p.accent.withValues(alpha: 0.16),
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
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.raised,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: field(p.hairline),
      enabledBorder: field(p.hairline),
      focusedBorder: field(p.accent, 1.5),
      errorBorder: field(p.negative),
      focusedErrorBorder: field(p.negative, 1.5),
      labelStyle: style(14, 20, w4, p.secondary),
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
          if (s.contains(WidgetState.hovered)) return Color.lerp(p.accent, p.text, 0.1);
          return p.accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? p.muted : p.onAccent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: WidgetStatePropertyAll(control),
        textStyle: buttonText,
        side: WidgetStatePropertyAll(BorderSide(color: p.hairline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) ? Color.lerp(p.raised, p.text, 0.05) : p.raised,
        ),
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
        shape: WidgetStatePropertyAll(control),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) ? p.text : p.muted),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) ? p.raised : Colors.transparent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        textStyle: buttonText,
        shape: WidgetStatePropertyAll(control),
        side: WidgetStatePropertyAll(BorderSide(color: p.hairline)),
        iconSize: const WidgetStatePropertyAll(16),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.raised : Colors.transparent,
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusDialog),
        side: BorderSide(color: p.hairline),
      ),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.secondary),
      barrierColor: Colors.black.withValues(alpha: brightness == Brightness.dark ? 0.6 : 0.3),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: p.shadow,
      menuPadding: const EdgeInsets.all(4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusTile),
        side: BorderSide(color: p.hairline),
      ),
      textStyle: textTheme.bodyMedium,
      labelTextStyle: WidgetStatePropertyAll(textTheme.bodyMedium),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(kRadiusRow),
        border: Border.all(color: p.hairline),
      ),
      textStyle: style(12, 16, w5, p.text),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.card,
      elevation: 0,
      contentTextStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusControl),
        side: BorderSide(color: p.hairline),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.secondary, strokeWidth: 2),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(2),
      thumbColor: WidgetStatePropertyAll(p.text.withValues(alpha: 0.12)),
    ),
  );
}
