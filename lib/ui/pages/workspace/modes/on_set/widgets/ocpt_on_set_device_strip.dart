// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_lens.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';

/// The line saying what is mounted on a device and where its numbering stands, under the row of
/// its opinion in the body of a role: for a camera the lens and the support, for a recorder the
/// support alone.
///
/// The lens is a control: touched, it asks for the lens mounted. An empty lens is dashed and says
/// what the shot list planned, if anything, without writing it. The support reads the card, the
/// reel, the number of the file in its frame (dashed with an open lock while it is to be checked,
/// solid with a closed lock once verified) and, for a recorder, how many microphones it carries;
/// touched, it opens the sheet of the devices. A callback that is null withholds the control, and
/// the line then shows plain text with neither fill nor border.
class OcptOnSetDeviceStrip extends StatelessWidget {
  /// The narrowest a lens control is, in logical pixels.
  static const double minLensWidth = 96;

  /// The side padding of a control, in logical pixels.
  static const double _padding = 10;

  /// The room kept against the rounding of a measured text, in logical pixels.
  static const double _slack = 4;

  /// The narrowest a prefix is worth showing, in logical pixels.
  static const double _minPrefixWidth = 24;

  /// The side of the lock closing the support control, in logical pixels.
  static const double _lockSize = 16;

  /// The kind of the device: a recorder has no lens.
  final OcptRecordingDeviceKind kind;

  /// The lens mounted, or an empty text when none was said.
  final String lens;

  /// The lens the shot list plans, or an empty text.
  final String plannedLens;

  /// Whether the planned lens is told once a different one is mounted: only when the take has a
  /// single camera, since the shot list plans one lens for the whole shot.
  final bool isLensGapShown;

  /// The label of the card the reel sits on, or null when the crew does not track its cards or the
  /// reel has none.
  final String? cardLabel;

  /// The label of the reel of a camera, or of the day folder of a recorder, or null when it has
  /// none.
  final String? reelLabel;

  /// The number of the file the device recorded.
  final String fileNumber;

  /// Whether the number was verified.
  final bool isVerified;

  /// How many microphones a recorder declares.
  final int microphoneCount;

  /// Called to type the lens, or null to withhold the control.
  final VoidCallback? onLensRequested;

  /// Called to open the sheet of the devices, or null to withhold the control.
  final VoidCallback? onNumbersRequested;

  /// Class constructor
  const OcptOnSetDeviceStrip({
    super.key,
    required this.kind,
    required this.lens,
    required this.plannedLens,
    required this.isLensGapShown,
    required this.cardLabel,
    required this.reelLabel,
    required this.fileNumber,
    required this.isVerified,
    required this.microphoneCount,
    required this.onLensRequested,
    required this.onNumbersRequested,
  });

  /// Build the line as a [Row] of the controls, or as a [Column] of two rows when they do not fit
  /// side by side.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final isCamera = kind == OcptRecordingDeviceKind.camera;
    final mounted = lens.trim();
    final planned = plannedLens.trim();
    final isLensEmpty = mounted.isEmpty;
    final lensText = isLensEmpty
        ? (planned.isEmpty ? tr.onSetStripLensEmpty : tr.onSetStripLensPlanned(planned))
        : mounted;
    final gapText = !isLensEmpty && isLensGapShown && ocptLensDiffers(planned, mounted)
        ? tr.onSetStripLensGap(planned)
        : null;
    // What the controls really draw is the style of the material under them, then their own: that
    // is what is measured, so that nothing is cut by a text measured narrower than it is drawn.
    final ambient = theme.textTheme.bodyMedium ?? const TextStyle();
    final markStyle = typography.listFigure.copyWith(fontWeight: FontWeight.w600);
    // The number is measured with its question mark in both states, so that the line does not
    // change shape when the number is verified.
    final markWidth =
        2 * _padding +
        ocptOnSetTextWidthOf('$fileNumber ?', theme.textTheme.titleLarge?.merge(markStyle), scaler);
    final micText = !isCamera && microphoneCount > 0
        ? tr.onSetMicrophoneCount(microphoneCount)
        : null;
    final figureStyle = ambient.merge(typography.listFigure);
    final micWidth = micText == null ? 0.0 : ocptOnSetTextWidthOf(micText, figureStyle, scaler);
    final lensSpan = _lensSpanOf(
      ambient: ambient,
      typography: typography,
      text: lensText,
      gapText: gapText,
      isEmpty: isLensEmpty,
      grey: theme.colorScheme.onSurfaceVariant,
    );
    final lensNatural =
        2 * _padding + 16 + metrics.gap + ocptOnSetSpanWidthOf(lensSpan, scaler) + _slack;
    final (mainText, fullText) = _prefixTextsOf(tr);
    final mainWidth = mainText.isEmpty ? 0.0 : ocptOnSetTextWidthOf(mainText, figureStyle, scaler);
    final fullWidth = fullText.isEmpty ? 0.0 : ocptOnSetTextWidthOf(fullText, figureStyle, scaler);
    // The number, the microphones and the lock, with the gaps between, without the prefix.
    final supportChildren = micText == null ? 3 : 4;
    final supportFixed =
        2 * _padding +
        markWidth +
        micWidth +
        _lockSize +
        metrics.gap * (supportChildren - 1) +
        _slack;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final lensWidth = math.max(lensNatural, minLensWidth);
        final lensBeside = math.min(lensWidth, width * 0.5);
        final besideRoom = width - lensBeside - metrics.gap;
        // The reel is never cut or dropped, and the lens is never cut, while putting the lens above
        // the rest would save them.
        final isStacked =
            isCamera &&
            (lensWidth > lensBeside ||
                besideRoom - supportFixed - (mainWidth == 0 ? 0 : mainWidth + metrics.gap) < 0);
        final supportWidth = isStacked || !isCamera ? width : besideRoom;
        final available = supportWidth - supportFixed - metrics.gap;
        final prefix = available < math.min(mainWidth, _minPrefixWidth)
            ? ''
            : (fullWidth <= available ? fullText : mainText);
        final lensControl = isCamera
            ? _OcptOnSetStripLens(strip: this, text: lensText, span: lensSpan, isEmpty: isLensEmpty)
            : null;
        final support = _OcptOnSetStripSupport(
          strip: this,
          prefix: prefix,
          prefixWidth: available,
          isNumberWhole: supportWidth >= supportFixed,
          markStyle: markStyle,
          micText: micText,
        );

        if (lensControl == null) {
          return SizedBox(height: metrics.small, child: support);
        }
        if (isStacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: metrics.gap,
            children: [
              SizedBox(
                height: metrics.small,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(width: math.min(lensWidth, width), child: lensControl),
                ),
              ),
              SizedBox(height: metrics.small, child: support),
            ],
          );
        }

        return SizedBox(
          height: metrics.small,
          child: Row(
            spacing: metrics.gap,
            children: [
              SizedBox(width: math.min(lensWidth, width * 0.5), child: lensControl),
              Expanded(child: support),
            ],
          ),
        );
      },
    );
  }

  /// Get the words before the number without the card, and with it: the reel of a camera or the
  /// folder of a recorder, then the card before it.
  (String, String) _prefixTextsOf(Tr tr) {
    final reel = reelLabel;
    final main = reel == null || reel.isEmpty
        ? ''
        : (kind == OcptRecordingDeviceKind.camera ? reel : tr.onSetRecorderFolder(reel));
    final card = cardLabel;
    final mainText = main.isEmpty ? '' : '$main ·';
    final full = card == null || card.isEmpty
        ? mainText
        : (mainText.isEmpty ? '$card ·' : '$card · $mainText');

    return (mainText, full);
  }

  /// Get the words naming the card and the reel (or the folder) whether they are shown or not.
  String _supportNamesOf(Tr tr) {
    final reel = reelLabel;
    final card = cardLabel;
    final main = reel == null || reel.isEmpty
        ? null
        : (kind == OcptRecordingDeviceKind.camera ? reel : tr.onSetRecorderFolder(reel));

    return [if (card != null && card.isNotEmpty) card, ?main].join(', ');
  }

  /// Get the span the lens control draws: the lens, then the planned one in grey when it differs.
  static TextSpan _lensSpanOf({
    required TextStyle ambient,
    required OcptOnSetTypography typography,
    required String text,
    required String? gapText,
    required bool isEmpty,
    required Color grey,
  }) => TextSpan(
    text: text,
    style: ambient.merge(typography.smallLabel.copyWith(color: isEmpty ? grey : null)),
    children: [
      if (gapText != null)
        TextSpan(
          text: ' $gapText',
          style: typography.listFigure.copyWith(color: grey, fontWeight: FontWeight.w500),
        ),
    ],
  );
}

/// The control of the lens, or its plain text when it is withheld.
class _OcptOnSetStripLens extends StatelessWidget {
  /// The line the control belongs to.
  final OcptOnSetDeviceStrip strip;

  /// The text of the lens.
  final String text;

  /// The span drawn, which the line measured: the lens, then the planned one when it differs.
  final TextSpan span;

  /// Whether no lens is mounted.
  final bool isEmpty;

  /// Class constructor
  const _OcptOnSetStripLens({
    required this.strip,
    required this.text,
    required this.span,
    required this.isEmpty,
  });

  /// Build the control, or its plain text when it is withheld.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: metrics.gap,
      children: [
        Icon(Icons.camera_outlined, size: 16, color: isEmpty ? grey : null),
        Flexible(child: Text.rich(span, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
    final tooltip = isEmpty ? text : Tr.of(context).onSetStripLensSemantics(text);
    final onPressed = strip.onLensRequested;
    if (onPressed == null) {
      return Semantics(
        label: tooltip,
        excludeSemantics: true,
        child: Align(alignment: Alignment.centerLeft, child: content),
      );
    }

    return OcptOnSetControl(
      onPressed: onPressed,
      look: isEmpty ? OcptOnSetControlLook.dashed : OcptOnSetControlLook.resting,
      height: OcptOnSetMetrics.of(context).small,
      padding: const EdgeInsets.symmetric(horizontal: OcptOnSetDeviceStrip._padding),
      tooltip: tooltip,
      child: content,
    );
  }
}

/// The control of the support: the words before the number, the number in its frame, the
/// microphones and the lock; or the same as plain text when the control is withheld.
class _OcptOnSetStripSupport extends StatelessWidget {
  /// The line the control belongs to.
  final OcptOnSetDeviceStrip strip;

  /// The words before the number.
  final String prefix;

  /// The width the prefix may take.
  final double prefixWidth;

  /// Whether the number is shown whole, so that the lock goes to the end.
  final bool isNumberWhole;

  /// The style of the number.
  final TextStyle markStyle;

  /// The words counting the microphones, or null.
  final String? micText;

  /// Class constructor
  const _OcptOnSetStripSupport({
    required this.strip,
    required this.prefix,
    required this.prefixWidth,
    required this.isNumberWhole,
    required this.markStyle,
    required this.micText,
  });

  /// Build the control, or its plain text when it is withheld.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;
    final onPressed = strip.onNumbersRequested;
    final mark = OcptFileNumberMark(
      fileNumber: strip.fileNumber,
      isVerified: strip.isVerified,
      height: (metrics.small * 0.65).roundToDouble(),
      style: markStyle,
      horizontalPadding: OcptOnSetDeviceStrip._padding,
      isLockShown: false,
    );
    final content = Row(
      spacing: metrics.gap,
      children: [
        if (prefix.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: prefixWidth),
            child: Text(
              prefix,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: typography.listFigure,
            ),
          ),
        if (isNumberWhole) mark else Flexible(child: mark),
        if (micText case final mics?)
          Text(mics, maxLines: 1, style: typography.listFigure.copyWith(color: grey)),
        if (isNumberWhole) const Spacer(),
        Icon(
          strip.isVerified ? Icons.lock : Icons.lock_open,
          size: OcptOnSetDeviceStrip._lockSize,
          color: strip.isVerified ? null : grey,
        ),
      ],
    );
    final numberLabel = strip.isVerified
        ? tr.onSetStripNumberVerified(strip.fileNumber)
        : tr.onSetStripNumberToVerify(strip.fileNumber);
    final names = strip._supportNamesOf(tr);
    final label = names.isEmpty ? numberLabel : '$names, $numberLabel';
    if (onPressed == null) {
      return Semantics(label: label, excludeSemantics: true, child: content);
    }

    return OcptOnSetControl(
      onPressed: onPressed,
      height: metrics.small,
      padding: const EdgeInsets.symmetric(horizontal: OcptOnSetDeviceStrip._padding),
      tooltip: label,
      child: content,
    );
  }
}
