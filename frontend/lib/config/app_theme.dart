import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app_colors.dart';
import 'design.dart';

/// The app's theme, built from [AppPalette] and the tokens in `design.dart`.
///
/// The look this sets up: a quiet, dense, almost monochrome instrument panel.
/// The primary colour is ink, not a brand hue, so a primary button is a black
/// (or in dark mode, a white) rectangle and the only coloured things on a
/// screen are states. Corners are moderate, borders are hairlines, and shadows
/// are a single soft layer - a card should feel like a sheet on a desk, not a
/// floating pane.
///
/// Type is smaller and tighter than shadcn's defaults, because every screen in
/// this app is a table, a list or a dashboard: the win is fitting one more row
/// on the screen, not generous headings.
class AppTheme {
  const AppTheme._();

  static ShadThemeData light() => _build(AppPalette.light);

  static ShadThemeData dark() => _build(AppPalette.dark);

  static ShadThemeData of(Brightness brightness) =>
      brightness == Brightness.dark ? dark() : light();

  /// The shadow a card wears. One layer, wide and soft: in light mode it reads
  /// as a lift, and in dark mode where shadows are nearly invisible the border
  /// carries the separation instead.
  static List<BoxShadow> cardShadow(AppSurfaces surfaces) => [
    BoxShadow(
      color: surfaces.shadow,
      blurRadius: 16,
      offset: const Offset(0, 2),
    ),
  ];

  /// The shadow a menu, popover or dialog wears: tighter and darker, so it
  /// reads as nearer the reader than a card.
  static List<BoxShadow> raisedShadow(AppSurfaces surfaces) => [
    BoxShadow(
      color: surfaces.shadow,
      blurRadius: 28,
      offset: const Offset(0, 8),
    ),
  ];

  static ShadColorScheme colorScheme(AppPalette palette) {
    final surfaces = palette.surfaces;
    return ShadColorScheme(
      background: surfaces.page,
      foreground: surfaces.ink,
      card: surfaces.card,
      cardForeground: surfaces.ink,
      popover: surfaces.raised,
      popoverForeground: surfaces.ink,
      // Ink as primary. This is the decision that gives the app its look.
      primary: surfaces.ink,
      primaryForeground: surfaces.inkInverse,
      secondary: surfaces.sunken,
      secondaryForeground: surfaces.ink,
      muted: surfaces.sunken,
      mutedForeground: surfaces.inkMuted,
      accent: surfaces.hover,
      accentForeground: surfaces.ink,
      // Destructive is the one place a component library insists on a colour,
      // so it is the same red a critical state wears - a delete button and an
      // expired paper mean the same kind of thing.
      destructive: palette.tone(Tone.critical).accent,
      destructiveForeground: const Color(0xFFFFFFFF),
      border: surfaces.border,
      input: surfaces.border,
      // The focus ring is ink, not a hue: it has to be visible on a white card
      // and on a tinted chip alike, and ink is the only colour that is.
      ring: surfaces.borderStrong,
      selection: surfaces.track,
    );
  }

  static ShadTextTheme textTheme(AppPalette palette) {
    final ink = palette.surfaces.ink;
    final muted = palette.surfaces.inkMuted;
    return ShadTextTheme(
      // A page title.
      h1Large: TextStyle(
        fontSize: 30,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: ink,
      ),
      h1: TextStyle(
        fontSize: 24,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: ink,
      ),
      // A section heading.
      h2: TextStyle(
        fontSize: 19,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: ink,
      ),
      // A card title.
      h3: TextStyle(
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      h4: TextStyle(
        fontSize: 14,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      p: TextStyle(fontSize: 14, height: 1.5, color: ink),
      lead: TextStyle(fontSize: 16, height: 1.5, color: muted),
      large: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600,
          color: ink),
      // A label, a column header, a chip.
      small: TextStyle(
        fontSize: 12.5,
        height: 1.35,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      // A caption or a hint.
      muted: TextStyle(fontSize: 12.5, height: 1.4, color: muted),
      table: TextStyle(fontSize: 13.5, height: 1.4, color: ink),
      list: TextStyle(fontSize: 14, height: 1.5, color: ink),
      blockquote: TextStyle(fontSize: 14, height: 1.5, color: muted),
    );
  }

  /// A number in a table or a KPI tile.
  ///
  /// Tabular figures, so a column of odometer readings lines up digit under
  /// digit instead of drifting - proportional figures make a numeric column
  /// genuinely harder to compare.
  static const List<FontFeature> numericFeatures = [
    FontFeature.tabularFigures(),
    FontFeature.slashedZero(),
  ];

  static TextStyle figure({
    required Color color,
    double fontSize = 26,
    FontWeight fontWeight = FontWeight.w700,
  }) => TextStyle(
    fontSize: fontSize,
    height: 1.1,
    fontWeight: fontWeight,
    letterSpacing: -0.5,
    color: color,
    fontFeatures: numericFeatures,
  );

  static ShadThemeData _build(AppPalette palette) {
    final surfaces = palette.surfaces;
    final scheme = colorScheme(palette);
    final text = textTheme(palette);

    return ShadThemeData(
      brightness: palette.brightness,
      colorScheme: scheme,
      textTheme: text,
      radius: Corner.control,
      breakpoints: ShadBreakpoints(
        sm: Layout.mediumFrom,
        md: Layout.mediumFrom,
        lg: Layout.expandedFrom,
        xl: Measure.page,
      ),
      cardTheme: ShadCardTheme(
        backgroundColor: surfaces.card,
        padding: const EdgeInsets.all(Gap.lg),
        radius: Corner.card,
        border: ShadBorder.all(color: surfaces.border, radius: Corner.card),
        shadows: cardShadow(surfaces),
      ),
      popoverTheme: ShadPopoverTheme(
        padding: const EdgeInsets.all(Gap.sm),
        decoration: ShadDecoration(
          color: surfaces.raised,
          border: ShadBorder.all(
            color: surfaces.border,
            radius: Corner.card,
          ),
          shadows: raisedShadow(surfaces),
        ),
      ),
      // The focus ring: 2px, offset by 2px, so it sits clear of the control's
      // own border instead of thickening it. Keyboard users need to see where
      // they are without guessing.
      decoration: ShadDecoration(
        border: ShadBorder.all(color: surfaces.border, radius: Corner.control),
        focusedBorder: ShadBorder.all(
          color: surfaces.ink,
          radius: Corner.control,
          width: 2,
          offset: 2,
        ),
        errorBorder: ShadBorder.all(
          color: palette.tone(Tone.critical).accent,
          radius: Corner.control,
          width: 1.5,
        ),
        labelStyle: text.small,
        descriptionStyle: text.muted,
        errorStyle: text.muted.copyWith(
          color: palette.tone(Tone.critical).onTint,
          fontWeight: FontWeight.w500,
        ),
        secondaryBorder: ShadBorder.none,
        secondaryFocusedBorder: ShadBorder.none,
      ),
      inputTheme: ShadInputTheme(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.md - 2,
        ),
        placeholderStyle: text.muted.copyWith(color: surfaces.inkFaint),
      ),
      tableTheme: ShadTableTheme(
        cellPadding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.md - 2,
        ),
        cellStyle: text.table,
        cellHeaderStyle: text.small.copyWith(color: surfaces.inkMuted),
      ),
      tooltipTheme: ShadTooltipTheme(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.sm,
          vertical: Gap.xs + 2,
        ),
        decoration: ShadDecoration(
          color: surfaces.ink,
          border: ShadBorder.all(color: surfaces.ink, radius: Corner.chip),
        ),
      ),
      separatorTheme: ShadSeparatorTheme(
        color: surfaces.border,
        thickness: 1,
      ),
    );
  }
}

/// Reading the design system off the live theme.
///
/// Every widget in the kit starts with `context.palette`, so a screen never
/// has to decide which brightness it is in - and a preview or a test that
/// wraps a subtree in a dark [ShadTheme] gets dark colours without anything
/// else changing.
extension AppThemeContext on BuildContext {
  AppPalette get palette =>
      AppPalette.forBrightness(ShadTheme.of(this).brightness);

  AppSurfaces get surfaces => palette.surfaces;

  ShadTextTheme get texts => ShadTheme.of(this).textTheme;

  /// The tone's colours in the current brightness.
  ToneColors toneColors(Tone tone) => palette.tone(tone);
}
