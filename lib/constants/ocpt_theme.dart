// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

library;

import 'package:act_themes_manager/act_themes_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// A pure scaling function applied to one size literal (a font size, a dimension or a radius) when
/// [buildOcptThemeModel] builds the theme.
///
/// `OcptMainAppUi` passes `flutter_screenutil`'s `.sp`/`.w`/`.r` extensions here on mobile, under
/// `ScreenUtilInit`; every other call site — including the module-level [ocptTheme] below — leaves
/// the parameter at its default, [_identityScaler], so desktop output stays byte-identical to a
/// theme with no scaling at all.
typedef OcptSizeScaler = double Function(double value);

/// Get the default [OcptSizeScaler]: returns [value] unchanged, so a theme built with no scaler
/// argument is byte-identical to a theme with no scaling concept at all.
double _identityScaler(double value) => value;

/// The seed color used to derive the whole light and dark color schemes.
///
/// This app is a "studio" tool (screenwriting/production), so the intent is to read like the
/// professional creative software it sits alongside (DaVinci Resolve, Frame.io): calm, near-black
/// neutral surfaces most of the time, with a single vivid, unmistakable accent reserved for
/// primary actions and selection. This particular blue-violet was picked because it stays legible
/// and clearly "electric" on both a near-black dark surface and a near-white light one, so the
/// same seed can honestly drive both [_lightColorScheme] and [_darkColorScheme].
const _seedColor = Color(0xFF6C5CE7);

/// The light color scheme: a standard Material 3 scheme derived from [_seedColor], with no
/// further overrides. It stays close to the Material defaults so the app reads as a normal, calm
/// productivity tool in bright environments.
final _lightColorScheme = ColorScheme.fromSeed(seedColor: _seedColor);

/// The dark color scheme: derived from [_seedColor] like [_lightColorScheme], but with its
/// neutral surface tones pulled down to near-black.
///
/// [ColorScheme.fromSeed]'s default dark surfaces are a mid-tone grey, which reads as generic
/// Material Design rather than as the deep, focused "studio" look the product wants (think of how
/// dark professional video/creative tools stay almost black outside of their accent color). The
/// surface family is overridden here for that reason, while [_seedColor]'s hue is kept for every
/// tonal surface so they still feel like part of the same coherent scheme, only darker.
final _darkColorScheme = ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.dark)
    .copyWith(
      surface: const Color(0xFF121114),
      onSurface: const Color(0xFFE7E5EA),
      surfaceContainerLowest: const Color(0xFF09090B),
      surfaceContainerLow: const Color(0xFF17161A),
      surfaceContainer: const Color(0xFF1C1B20),
      surfaceContainerHigh: const Color(0xFF242329),
      surfaceContainerHighest: const Color(0xFF2C2B32),
      outline: const Color(0xFF3D3B45),
      outlineVariant: const Color(0xFF29282E),
    );

/// The project poster tint family for dark theme: violet, blue, pink, green and amber, vivid
/// enough to read as distinct posters against the dark scheme's near-black card background.
/// `OcptProjectCard` indexes into this list by a stable hash of the project path.
const _darkProjectPosterTints = <Color>[
  Color(0xFF8B7FF0),
  Color(0xFF5B8DEF),
  Color(0xFFE0629B),
  Color(0xFF4CAF7D),
  Color(0xFFE0A73E),
];

/// The light-theme counterpart of [_darkProjectPosterTints]: the same five hues, lightened and
/// desaturated so they stay calm against the light scheme's near-white card background.
const _lightProjectPosterTints = <Color>[
  Color(0xFFC9C0F5),
  Color(0xFFBFD4F5),
  Color(0xFFF2C7DB),
  Color(0xFFC3E3D1),
  Color(0xFFF2DDB0),
];

/// The shot list's "already shot" green for dark theme: the same hue as the green poster tint of
/// [_darkProjectPosterTints], so the two colour families read as one palette.
const _darkShotStatusShot = Color(0xFF4CAF7D);

/// The shot list's "retake"/needs-attention amber for dark theme, matching the mock-up's own
/// warning colour.
const _darkShotStatusRetake = Color(0xFFFFB27F);

/// The light-theme counterpart of [_darkShotStatusShot]: the same hue, darkened so it still
/// carries against a near-white surface.
const _lightShotStatusShot = Color(0xFF2E7D52);

/// The light-theme counterpart of [_darkShotStatusRetake]: the same hue, darkened so it still
/// carries against a near-white surface.
const _lightShotStatusRetake = Color(0xFFB4601C);

/// The small corner radius: dropdowns/text fields, the scrollbar thumb and icon buttons.
///
/// Single source of truth for the shell widgets, which read this constant instead of re-declaring
/// their own radius.
const double ocptRadiusSmall = 6;

/// The medium corner radius: filled/outlined/text buttons and every menu surface (popup menu,
/// dropdown menu popup, `MenuAnchor`).
const double ocptRadiusMedium = 8;

/// The large corner radius: cards.
const double ocptRadiusLarge = 10;

/// The height of the shell's top toolbar band.
const double ocptToolbarHeight = 44;

/// The size of the toolbar's chrome buttons (the dock toggles, save and the `⋮` overflow), a
/// notch above the 28 px minimum the `iconButtonTheme` gives a mode's own controls, so the chrome
/// group reads as slightly weightier than whatever the active mode puts before it.
const double ocptToolbarChromeButtonSize = 30;

/// The height of the shell's bottom mode-switcher band.
const double ocptModeSwitcherHeight = 64;

/// Build the "on set" variant of [base], which the on-set mode applies to its own subtree: the
/// dense component themes give way to the three control heights of [metrics], so no widget of the
/// mode declares a size of its own. The [metrics] and the [typography] (the one matching the
/// metrics when none is given) are added to the theme's extensions, where [OcptOnSetMetrics.of] and
/// [OcptOnSetTypography.of] find them.
///
/// Buttons are [OcptOnSetMetrics.medium] high unless a widget asks for the large size
/// (`ocptOnSetLargeButtonStyle`), and their label is [OcptOnSetTypography.mediumLabel]. An outlined
/// button, the ordinary one, is a raised surface with a 1 px outline, a filled button is the accent
/// action and a text button stays transparent. Icon buttons are [OcptOnSetMetrics.small] square,
/// and a list tile is [OcptOnSetMetrics.medium] high. A segmented button is
/// [OcptOnSetMetrics.small] high through its density, which a chip, whose theme has none, takes
/// from `ocptOnSetSmallDensity` itself.
ThemeData ocptOnSetThemeOf(
  ThemeData base,
  OcptOnSetMetrics metrics, {
  OcptOnSetTypography? typography,
}) {
  final fonts = typography ?? OcptOnSetTypography.matching(metrics);
  final medium = Size(metrics.medium, metrics.medium);
  final small = Size(metrics.small, metrics.small);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  // Below the interactive minimum, a chip or a segment padded to it would be squeezed back into
  // its box and draw its label low; at or above it, the padding is what makes it that high.
  final tapTarget = metrics.small < kMinInteractiveDimension
      ? MaterialTapTargetSize.shrinkWrap
      : MaterialTapTargetSize.padded;

  ButtonStyle? tall(ButtonStyle? style) => (style ?? const ButtonStyle()).copyWith(
    minimumSize: WidgetStatePropertyAll(medium),
    maximumSize: WidgetStatePropertyAll(Size.fromHeight(metrics.large)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
    shape: WidgetStatePropertyAll(shape),
    textStyle: WidgetStatePropertyAll(fonts.mediumLabel),
  );

  final scheme = base.colorScheme;
  final outlined = tall(base.outlinedButtonTheme.style)?.copyWith(
    backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
    foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
    side: WidgetStatePropertyAll(BorderSide(color: scheme.outline)),
  );

  return base.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: tall(base.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined),
    textButtonTheme: TextButtonThemeData(style: tall(base.textButtonTheme.style)),
    iconButtonTheme: IconButtonThemeData(
      style: (base.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
        minimumSize: WidgetStatePropertyAll(small),
        maximumSize: WidgetStatePropertyAll(small),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: (base.segmentedButtonTheme.style ?? const ButtonStyle()).copyWith(
        tapTargetSize: tapTarget,
        visualDensity: ocptOnSetSmallDensity(metrics),
      ),
    ),
    listTileTheme: base.listTileTheme.copyWith(minTileHeight: metrics.medium),
    materialTapTargetSize: tapTarget,
    visualDensity: VisualDensity.standard,
    extensions: [
      ...base.extensions.values.where((e) => e is! OcptOnSetMetrics && e is! OcptOnSetTypography),
      metrics,
      fonts,
    ],
  );
}

/// Get the visual density that brings a chip or a segment of the on-set mode down to
/// [OcptOnSetMetrics.small], so that its label stays centred: both are 40 px high at the standard
/// density once shrink-wrapped (a chip counts half the adjustment from 34 px, which lands on the
/// same height), and a fixed box smaller than that would push their label down. A touch platform,
/// whose small height reaches the interactive minimum, keeps the standard density.
VisualDensity ocptOnSetSmallDensity(OcptOnSetMetrics metrics) =>
    VisualDensity(vertical: ((metrics.small - 40) / 4).clamp(VisualDensity.minimumDensity, 0));

/// Get the style of a decision button of the on-set mode — one that decides or creates — which is
/// [OcptOnSetMetrics.large] high, the one height [ocptOnSetThemeOf] leaves to be asked for, with
/// the [OcptOnSetTypography.largeLabel].
ButtonStyle ocptOnSetLargeButtonStyle(OcptOnSetMetrics metrics, OcptOnSetTypography typography) =>
    ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(metrics.large, metrics.large)),
      maximumSize: WidgetStatePropertyAll(Size.fromHeight(metrics.large)),
      textStyle: WidgetStatePropertyAll(typography.largeLabel),
    );

/// Get the style of a button of the on-set mode that is small by nature — a button going to the
/// previous or the next take — which is [OcptOnSetMetrics.small] high, with the
/// [OcptOnSetTypography.smallLabel].
ButtonStyle ocptOnSetSmallButtonStyle(OcptOnSetMetrics metrics, OcptOnSetTypography typography) =>
    ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(metrics.small, metrics.small)),
      maximumSize: WidgetStatePropertyAll(Size.fromHeight(metrics.small)),
      textStyle: WidgetStatePropertyAll(typography.smallLabel),
    );

/// The label style of a decisive control of the on-set mode (a verdict, a round button, the
/// central gesture): bold, and nothing else, so it merges with the button's own text style instead
/// of replacing its font and size as a [ButtonStyle.textStyle] would.
const TextStyle ocptOnSetBoldLabel = TextStyle(fontWeight: FontWeight.w700);

/// Get the style of a button of the on-set mode that only changes its label to the
/// [OcptOnSetTypography.smallLabel]: a segment of a choice, a chip.
ButtonStyle ocptOnSetSmallLabelStyle(OcptOnSetTypography typography) =>
    ButtonStyle(textStyle: WidgetStatePropertyAll(typography.smallLabel));

/// Get the style of a round button of the on-set mode — the timer, the circling of a take — whose
/// diameter is [OcptOnSetMetrics.large], with the [OcptOnSetTypography.smallLabel].
ButtonStyle ocptOnSetRoundButtonStyle(OcptOnSetMetrics metrics, OcptOnSetTypography typography) =>
    ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
      maximumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
      textStyle: WidgetStatePropertyAll(typography.smallLabel),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      shape: const WidgetStatePropertyAll(CircleBorder()),
    );

/// Get the style of a button of the on-set mode that is on — the access whose sheet is open, the
/// chosen entry of a choice: a wash of the accent, its 1 px border and the plain text colour.
ButtonStyle ocptOnSetSelectedButtonStyle(ColorScheme scheme) => ButtonStyle(
  backgroundColor: WidgetStatePropertyAll(scheme.primary.withValues(alpha: 0.3)),
  foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
  side: WidgetStatePropertyAll(BorderSide(color: scheme.primary)),
);

/// The padding on each side of the word of a verdict button, in logical pixels: narrow, so that
/// three verdicts and the circled button share one line of a 360 px wide phone.
const double ocptOnSetVerdictButtonSidePadding = 8;

/// Get the style of a verdict button of the on-set mode, [OcptOnSetMetrics.large] high.
///
/// Unlit, it carries a 2 px border of its verdict colour, a faint wash of it and a label of that
/// colour (a lighter tint on a dark surface, a shade deeper than the fill on a light one, so it
/// stays readable over the wash): the buttons tell apart before they are touched. [isLit] makes it
/// the solid fill of the verdict with a white label. A verdict that decides nothing gets the
/// ordinary look.
ButtonStyle ocptOnSetVerdictButtonStyle(
  ThemeData theme,
  OcptOnSetMetrics metrics,
  OcptOnSetTypography typography,
  OcptTakeVerdict verdict, {
  required bool isLit,
}) {
  final (fill, tint) = switch (verdict) {
    OcptTakeVerdict.good => (
      const Color(ocptVerdictGoodFillColor),
      const Color(ocptVerdictGoodDarkTintColor),
    ),
    OcptTakeVerdict.partial => (
      const Color(ocptVerdictPartialFillColor),
      const Color(ocptVerdictPartialDarkTintColor),
    ),
    OcptTakeVerdict.noGood => (
      const Color(ocptVerdictNoGoodFillColor),
      const Color(ocptVerdictNoGoodDarkTintColor),
    ),
    OcptTakeVerdict.undecided => (theme.colorScheme.primary, theme.colorScheme.onSurface),
  };
  final label = theme.brightness == Brightness.dark
      ? tint
      : Color.lerp(fill, const Color(0xFF000000), 0.15)!;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

  return ocptOnSetLargeButtonStyle(metrics, typography).copyWith(
    shape: WidgetStatePropertyAll(shape),
    // A verdict button is as wide as the row gives it: three of them in a narrow column must fit.
    minimumSize: WidgetStatePropertyAll(Size(0, metrics.large)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: ocptOnSetVerdictButtonSidePadding),
    ),
    backgroundColor: WidgetStatePropertyAll(isLit ? fill : fill.withValues(alpha: 0.08)),
    foregroundColor: WidgetStatePropertyAll(isLit ? const Color(ocptVerdictOnFillColor) : label),
    side: WidgetStatePropertyAll(
      BorderSide(color: isLit ? fill : fill.withValues(alpha: 0.75), width: 2),
    ),
  );
}

/// Get the style of the round "circled" button of the on-set mode: the ordinary round look while
/// the take is not circled, and while [isCircled] a gold border (5 px on a touch platform, thinner
/// in proportion with lower targets) with a gold wash and a label of a lighter gold on a dark
/// surface, a deeper one on a light surface.
ButtonStyle ocptOnSetCircledButtonStyle(
  ThemeData theme,
  OcptOnSetMetrics metrics,
  OcptOnSetTypography typography, {
  required bool isCircled,
}) {
  final base = ocptOnSetRoundButtonStyle(metrics, typography);
  if (!isCircled) {
    return base;
  }

  const gold = Color(ocptCircledGoldColor);
  final isDark = theme.brightness == Brightness.dark;

  return base.copyWith(
    backgroundColor: WidgetStatePropertyAll(gold.withValues(alpha: 0.12)),
    foregroundColor: WidgetStatePropertyAll(
      Color.lerp(gold, isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000), 0.3),
    ),
    side: WidgetStatePropertyAll(
      BorderSide(color: gold, width: 5 * metrics.large / OcptOnSetMetrics.touch.large),
    ),
  );
}

/// The opacity applied to [ColorScheme.primary] for a selected control's background (an icon
/// button toggled on, the active entry of the mode switcher), so the tint reads as a soft wash
/// rather than a solid fill.
const double ocptSelectedStateAlpha = 0.16;

/// The horizontal inset every row of a data table gets, in logical pixels — the budget mode's
/// tables to begin with.
///
/// A row is its own click target: it paints a hover wash and, selected, a tinted background. Drawn
/// without this, that wash runs edge to edge against the card's own border and the first column's
/// text touches it, which reads as a rendering fault rather than as a row. The **header row takes
/// the very same inset**, since the two share one set of fixed column widths and insetting only
/// the rows would slide every figure out from under its own heading.
const double ocptTableRowHorizontalPadding = 12;

/// The mouse cursor every clickable control of the app shows: the pointing hand when the control
/// is enabled, the plain arrow when it is disabled.
///
/// Material's own default is [WidgetStateMouseCursor.adaptiveClickable], which only resolves to
/// the hand on the web and leaves the plain arrow everywhere else, so nothing on Linux or Windows
/// would show a click affordance under the pointer. This app is a mouse-first desktop tool where
/// custom-drawn surfaces (project cards, mode switcher entries, dock tabs, the toolbar's back
/// badge) are as clickable as its buttons, so the hand is used throughout instead.
///
/// The component themes below hand it to every Material control that reads one from the theme;
/// the widgets Material gives no theme hook for (`DropdownButton`, and every [InkWell] the app
/// builds itself) pass this same constant at their call site.
const WidgetStateMouseCursor ocptClickableCursor = WidgetStateMouseCursor.clickable;

/// Build the dense UI type scale of the studio design system from [baseThemeData]'s own
/// [ThemeData.textTheme], via [TextTheme.copyWith] so every slot keeps the brightness-correct
/// default color Material 3 computed for it (a hand-written [TextTheme] would lose that).
///
/// Only [TextStyle.fontSize] changes; weights, letter spacing and colors are left exactly as
/// Material 3 derived them, so the Material slot semantics existing call sites rely on (e.g.
/// `theme.textTheme.labelSmall` for the status bar) keep meaning what they mean today, just
/// smaller/denser.
///
/// The mapping from stock Material 3 sizes to the studio scale's five sizes (22, 13, 12, 11, 10)
/// follows the two data points the design gives explicitly — the app's biggest heading
/// ([TextTheme.headlineSmall], stock 24) becomes the scale's 22 px "title", and its smallest
/// label ([TextTheme.labelSmall], stock 11) becomes the scale's smallest 10 px — and interpolates
/// the remaining slots in between, one notch per Material tier, keeping each family's stock
/// ordering (title > body > label) intact:
///
/// | Slot | Stock size | Dense size |
/// | --- | --- | --- |
/// | `headlineSmall` | 24 | 22 (the "title") |
/// | `titleMedium` | 16 | 13 |
/// | `titleSmall` | 14 | 12 |
/// | `bodyLarge` | 16 | 13 |
/// | `bodyMedium` | 14 | 12 |
/// | `bodySmall` | 12 | 11 |
/// | `labelLarge` | 14 | 11 |
/// | `labelMedium` | 12 | 10 |
/// | `labelSmall` | 11 | 10 |
///
/// `displayLarge`/`displayMedium`/`displaySmall`, `headlineLarge`/`headlineMedium` and
/// `titleLarge` are left untouched: nothing in the app renders through them today, so there is no
/// existing call site to keep dense and no data point in the design to place them against.
///
/// [sp] scales every [TextStyle.fontSize] below; it defaults to [_identityScaler], so calling this
/// with no [sp] argument reproduces today's dense scale exactly.
TextTheme _buildTextTheme({required ThemeData baseThemeData, OcptSizeScaler sp = _identityScaler}) {
  final base = baseThemeData.textTheme;
  return base.copyWith(
    headlineSmall: base.headlineSmall?.copyWith(fontSize: sp(22)),
    titleMedium: base.titleMedium?.copyWith(fontSize: sp(13)),
    titleSmall: base.titleSmall?.copyWith(fontSize: sp(12)),
    bodyLarge: base.bodyLarge?.copyWith(fontSize: sp(13)),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: sp(12)),
    bodySmall: base.bodySmall?.copyWith(fontSize: sp(11)),
    labelLarge: base.labelLarge?.copyWith(fontSize: sp(11)),
    labelMedium: base.labelMedium?.copyWith(fontSize: sp(10)),
    labelSmall: base.labelSmall?.copyWith(fontSize: sp(10)),
  );
}

/// Build the studio design system's component themes from [baseThemeData] (already carrying the
/// dense [TextTheme] [_buildTextTheme] produced, since [ActThemeModel] applies
/// `overrideDefaultTextTheme` before `overrideDefaultThemeData`).
///
/// Every color read below comes from `baseThemeData.colorScheme`, never a literal hex, so this one
/// builder serves both [_lightColorScheme] and [_darkColorScheme] correctly.
///
/// [sp] scales every font size, [w] every other dimension (padding, spacing, stroke widths) and
/// [r] every corner radius; all three default to [_identityScaler], so calling this with no scaler
/// argument reproduces today's component themes exactly.
ThemeData _buildThemeData({
  required ThemeData baseThemeData,
  OcptSizeScaler sp = _identityScaler,
  OcptSizeScaler w = _identityScaler,
  OcptSizeScaler r = _identityScaler,
}) {
  final colorScheme = baseThemeData.colorScheme;
  final textTheme = baseThemeData.textTheme;

  return baseThemeData.copyWith(
    // Flat, bordered card: `surfaceContainerLow` fill, a 1 px `outlineVariant` border instead of
    // the stock elevation tint, and the large radius.
    cardTheme: CardThemeData(
      color: colorScheme.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusLarge)),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
    // Medium radius instead of the stock stadium shape, a denser 9x16 padding and a smaller,
    // semibold label. Colors are left to Material 3's own default resolution (`primary`/
    // `onPrimary`), which is already colorScheme-driven.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
        padding: EdgeInsets.symmetric(horizontal: w(16), vertical: w(9)),
        textStyle: textTheme.labelLarge?.copyWith(fontSize: sp(12), fontWeight: FontWeight.w600),
        enabledMouseCursor: SystemMouseCursors.click,
        disabledMouseCursor: SystemMouseCursors.basic,
      ),
    ),
    // Medium radius instead of the stock stadium shape. The border stays `outline` and the fill
    // stays transparent, exactly as stock Material 3 already resolves them, so only the shape
    // changes; `side` is still spelled out explicitly (rather than left to the default) so this
    // theme is the one legible place that color comes from.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
        side: BorderSide(color: colorScheme.outline),
        backgroundColor: Colors.transparent,
        enabledMouseCursor: SystemMouseCursors.click,
        disabledMouseCursor: SystemMouseCursors.basic,
      ),
    ),
    // Not itemized in the design table on its own, but kept visually consistent with its filled
    // and outlined siblings: same medium radius, default colors untouched.
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
        enabledMouseCursor: SystemMouseCursors.click,
        disabledMouseCursor: SystemMouseCursors.basic,
      ),
    ),
    // Square-ish, small-radius icon buttons instead of the stock 40 px circle, with a soft
    // `primary` wash at [ocptSelectedStateAlpha] when toggled on (the format/preview/syntax
    // toggles all use `IconButton.isSelected`) instead of the stock behavior.
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusSmall))),
        ),
        minimumSize: WidgetStatePropertyAll(Size(w(28), w(28))),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        // The stock 48 px touch target would otherwise silently win over the 28 px minimum above,
        // making every icon button taller than the [ocptToolbarHeight] band it sits in and a row
        // of them far wider than a desktop toolbar has room for. This is a mouse-first desktop
        // app, so the button *is* its own target.
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        mouseCursor: ocptClickableCursor,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colorScheme.primary.withValues(alpha: ocptSelectedStateAlpha)
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.onSurfaceVariant,
        ),
      ),
    ),
    // Filled, bordered, dense text fields instead of the stock underline: `surfaceContainer` fill,
    // a 1 px `outline` border (thicker and `primary` when focused, `error` on error), small
    // radius.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colorScheme.surfaceContainer,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: w(12), vertical: w(10)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
        borderSide: BorderSide(color: colorScheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
        borderSide: BorderSide(color: colorScheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
        borderSide: BorderSide(color: colorScheme.primary, width: w(2)),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
        borderSide: BorderSide(color: colorScheme.error, width: w(2)),
      ),
    ),
    // The app has no `DropdownMenu` call site yet (today's dropdowns use the older
    // `DropdownButton`, which has no dedicated component theme), but the design table's "dropdown
    // / text field" row is wired up here too so a future `DropdownMenu` inherits it for free: the
    // same dense field styling as [inputDecorationTheme], with its popup list styled like
    // [popupMenuTheme] below.
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: textTheme.bodyMedium,
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colorScheme.surfaceContainer,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
      ),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainerHigh),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
        ),
        mouseCursor: ocptClickableCursor,
      ),
    ),
    // `surfaceContainerHigh`, medium radius, a soft (low) shadow instead of the stock small radius
    // and mid elevation, and the design's 6 px menu padding (the space around the item list, top
    // and bottom).
    popupMenuTheme: PopupMenuThemeData(
      color: colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
      elevation: 3,
      menuPadding: EdgeInsets.symmetric(vertical: w(6)),
      mouseCursor: ocptClickableCursor,
    ),
    // Not itemized in the design table on its own (nothing in the app builds a `MenuAnchor` yet),
    // kept visually consistent with [popupMenuTheme] so a future one inherits the same surface.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainerHigh),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(ocptRadiusMedium))),
        ),
        mouseCursor: ocptClickableCursor,
      ),
    ),
    // A `MenuAnchor`'s own entries are buttons rather than menu surfaces, so they take their
    // cursor from here rather than from [menuTheme] above.
    menuButtonTheme: const MenuButtonThemeData(
      style: ButtonStyle(mouseCursor: ocptClickableCursor),
    ),
    // The tick boxes and toggles: nothing but their cursor is overridden, Material 3's own colors
    // and shapes being already colorScheme-driven. Only the checkbox has a call site today (the
    // PDF export options), the other two are wired up so a future one inherits it for free.
    checkboxTheme: const CheckboxThemeData(mouseCursor: ocptClickableCursor),
    radioTheme: const RadioThemeData(mouseCursor: ocptClickableCursor),
    switchTheme: const SwitchThemeData(mouseCursor: ocptClickableCursor),
    // A thin `outlineVariant` line with no surrounding space, instead of the stock 16 px of
    // vertical breathing room.
    dividerTheme: DividerThemeData(color: colorScheme.outlineVariant, thickness: w(1), space: w(1)),
    // A thin, always-visible `outline` thumb over a transparent track, instead of the platform
    // default.
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(colorScheme.outline),
      trackColor: const WidgetStatePropertyAll(Colors.transparent),
      trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
      thickness: WidgetStatePropertyAll(w(10)),
      radius: Radius.circular(r(ocptRadiusSmall)),
      crossAxisMargin: w(2),
      mainAxisMargin: w(2),
    ),
    // Not itemized in the design table on its own; kept at Material 3's own `inverseSurface` /
    // `onInverseSurface` colors (already colorScheme-driven), only tightened to the small radius
    // for consistency with every other surface this theme defines.
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(r(ocptRadiusSmall)),
      ),
      textStyle: textTheme.bodySmall?.copyWith(color: colorScheme.onInverseSurface),
    ),
  );
}

/// Define the light and dark themes of the app.
///
/// [OcptSpecificColors] carries the application-specific colors that fall outside the standard
/// Material 3 [ColorScheme]: `previewBackdrop` (the light value matches [_lightColorScheme]'s own
/// `surfaceContainerLow`, so light mode stays byte-identical to the shared dock background, while
/// the dark value is forced to white so the raw-mode preview still reads as paper in dark theme),
/// `projectPosterTints` ([_lightProjectPosterTints] / [_darkProjectPosterTints]) and the shot
/// list's two status colors ([_lightShotStatusShot] / [_darkShotStatusShot] and
/// [_lightShotStatusRetake] / [_darkShotStatusRetake]).
///
/// [_buildTextTheme] and [_buildThemeData] carry the studio design system's density, shapes and
/// type scale; both read every color from the [ThemeData] they are handed, so the same pair of
/// builders serves [_lightColorScheme] and [_darkColorScheme] correctly.
///
/// `fontFamily` is bundled explicitly (`assets/fonts/roboto/`) rather than left to the platform
/// default: Flutter's Material default already resolves to Roboto, but only Linux ships it
/// out of the box, so leaving it unset would make Windows fall back to a different system font.
///
/// [sp], [w] and [r] are forwarded to [_buildTextTheme] and [_buildThemeData]; on mobile,
/// `OcptMainAppUi` passes `flutter_screenutil`'s `.sp`/`.w`/`.r` extensions here, under
/// `ScreenUtilInit`. All three default to [_identityScaler], so [ocptTheme] below — built with no
/// argument — stays byte-identical to a theme with no scaling concept at all.
ActThemeModel<OcptSpecificColors> buildOcptThemeModel({
  OcptSizeScaler sp = _identityScaler,
  OcptSizeScaler w = _identityScaler,
  OcptSizeScaler r = _identityScaler,
}) => ActThemeModel<OcptSpecificColors>(
  lightColors: ActThemeColors<OcptSpecificColors>(
    colorScheme: _lightColorScheme,
    colorExtensions: OcptSpecificColors(
      previewBackdrop: _lightColorScheme.surfaceContainerLow,
      projectPosterTints: _lightProjectPosterTints,
      shotStatusShot: _lightShotStatusShot,
      shotStatusRetake: _lightShotStatusRetake,
    ),
  ),
  darkColors: ActThemeColors<OcptSpecificColors>(
    colorScheme: _darkColorScheme,
    colorExtensions: const OcptSpecificColors(
      previewBackdrop: Colors.white,
      projectPosterTints: _darkProjectPosterTints,
      shotStatusShot: _darkShotStatusShot,
      shotStatusRetake: _darkShotStatusRetake,
    ),
  ),
  fontFamily: ocptUiFontFamily,
  overrideDefaultTextTheme: ({required baseThemeData}) =>
      _buildTextTheme(baseThemeData: baseThemeData, sp: sp),
  overrideDefaultThemeData: ({required baseThemeData}) =>
      _buildThemeData(baseThemeData: baseThemeData, sp: sp, w: w, r: r),
);

/// The app's default theme model, built with no scaling ([buildOcptThemeModel]'s identity
/// defaults) — this is the theme every desktop build uses, and it is byte-identical to the theme
/// this file defined before the mobile responsive scaling was introduced.
final ocptTheme = buildOcptThemeModel();
