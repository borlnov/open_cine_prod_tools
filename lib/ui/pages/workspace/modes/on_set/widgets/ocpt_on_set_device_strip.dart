// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_lens.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_camera_body_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_minute_clock.dart';

/// The line saying what is mounted on a device and where its numbering stands, under the row of
/// its opinion in the body of a role: for a camera the body, the lens and the support, for a
/// recorder the support alone.
///
/// The body is a control: touched, it asks for the body of the camera. Its name is followed by what
/// the time of day says of its return, built again at each minute; a long name is cut, the words
/// after it are not. An empty one is dashed. The three sit on one line when they fit, otherwise the
/// body and the lens go above the support.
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

  /// The narrowest a body control is, in logical pixels.
  static const double minBodyWidth = 96;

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

  /// The element that is the body of the camera, or null when none was said or it is gone from the
  /// catalogue.
  final OcptElement? cameraBody;

  /// Asks what time it is, which decides what is said of the return of the body.
  final DateTime Function() clock;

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

  /// Called to choose the body, or null to withhold the control.
  final VoidCallback? onCameraBodyRequested;

  /// Called to type the lens, or null to withhold the control.
  final VoidCallback? onLensRequested;

  /// Called to open the sheet of the devices, or null to withhold the control.
  final VoidCallback? onNumbersRequested;

  /// Class constructor
  const OcptOnSetDeviceStrip({
    super.key,
    required this.kind,
    required this.cameraBody,
    this.clock = DateTime.now,
    required this.lens,
    required this.plannedLens,
    required this.isLensGapShown,
    required this.cardLabel,
    required this.reelLabel,
    required this.fileNumber,
    required this.isVerified,
    required this.microphoneCount,
    required this.onCameraBodyRequested,
    required this.onLensRequested,
    required this.onNumbersRequested,
  });

  /// Build the line as an [OcptMinuteClock] over its controls.
  @override
  Widget build(BuildContext context) => OcptMinuteClock(
    clock: clock,
    builder: (context, now) => _OcptOnSetStripLayout(strip: this, now: now),
  );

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

/// The controls of an [OcptOnSetDeviceStrip] at one time of day, laid out for the width given.
class _OcptOnSetStripLayout extends StatelessWidget {
  /// The line being laid out.
  final OcptOnSetDeviceStrip strip;

  /// The time it is.
  final DateTime now;

  /// Class constructor
  const _OcptOnSetStripLayout({required this.strip, required this.now});

  /// Build the line as a [Row] of the controls, or as a [Column] of rows when they do not fit side
  /// by side.
  @override
  Widget build(BuildContext context) {
    final OcptOnSetDeviceStrip(
      :kind,
      :cameraBody,
      :lens,
      :plannedLens,
      :isLensGapShown,
      :fileNumber,
      :microphoneCount,
    ) = strip;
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
        2 * OcptOnSetDeviceStrip._padding +
        ocptOnSetTextWidthOf('$fileNumber ?', theme.textTheme.titleLarge?.merge(markStyle), scaler);
    final micText = !isCamera && microphoneCount > 0
        ? tr.onSetMicrophoneCount(microphoneCount)
        : null;
    final figureStyle = ambient.merge(typography.listFigure);
    final micWidth = micText == null ? 0.0 : ocptOnSetTextWidthOf(micText, figureStyle, scaler);
    final lensSpan = OcptOnSetDeviceStrip._lensSpanOf(
      ambient: ambient,
      typography: typography,
      text: lensText,
      gapText: gapText,
      isEmpty: isLensEmpty,
      grey: theme.colorScheme.onSurfaceVariant,
    );
    final lensNatural =
        2 * OcptOnSetDeviceStrip._padding +
        16 +
        metrics.gap +
        ocptOnSetSpanWidthOf(lensSpan, scaler) +
        OcptOnSetDeviceStrip._slack;
    final body = cameraBody;
    final bodyMark = body == null ? null : ocptOnSetCameraBodyMarkOf(context, body, now);
    final bodyName = body?.name ?? tr.onSetStripBodyEmpty;
    final bodySuffix = bodyMark == null ? null : ' · ${bodyMark.text}';
    final bodyStyle = ambient.merge(typography.smallLabel);
    // What the body control takes besides its name, then whole and at the narrowest it is worth
    // showing beside the lens: enough to keep what follows the name.
    final bodyFixed =
        2 * OcptOnSetDeviceStrip._padding +
        16 +
        metrics.gap +
        (bodySuffix == null ? 0 : ocptOnSetTextWidthOf(bodySuffix, bodyStyle, scaler)) +
        OcptOnSetDeviceStrip._slack;
    final bodyNatural = math.max(
      bodyFixed + ocptOnSetTextWidthOf(bodyName, bodyStyle, scaler),
      OcptOnSetDeviceStrip.minBodyWidth,
    );
    final bodyNarrowest = math.min(
      bodyNatural,
      math.max(
        bodyFixed + 2 * OcptOnSetDeviceStrip._minPrefixWidth,
        OcptOnSetDeviceStrip.minBodyWidth,
      ),
    );
    final (mainText, fullText) = strip._prefixTextsOf(tr);
    final mainWidth = mainText.isEmpty ? 0.0 : ocptOnSetTextWidthOf(mainText, figureStyle, scaler);
    final fullWidth = fullText.isEmpty ? 0.0 : ocptOnSetTextWidthOf(fullText, figureStyle, scaler);
    // The number, the microphones and the lock, with the gaps between, without the prefix.
    final supportChildren = micText == null ? 3 : 4;
    final supportFixed =
        2 * OcptOnSetDeviceStrip._padding +
        markWidth +
        micWidth +
        OcptOnSetDeviceStrip._lockSize +
        metrics.gap * (supportChildren - 1) +
        OcptOnSetDeviceStrip._slack;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final lensWidth = math.max(lensNatural, OcptOnSetDeviceStrip.minLensWidth);
        final prefixRoom = fullWidth == 0 ? 0.0 : fullWidth + metrics.gap;
        final isOneLine =
            isCamera &&
            bodyNatural + lensWidth + 2 * metrics.gap + supportFixed + prefixRoom <= width;
        final supportWidth = isOneLine ? width - bodyNatural - lensWidth - 2 * metrics.gap : width;
        final available = supportWidth - supportFixed - metrics.gap;
        final prefix = available < math.min(mainWidth, OcptOnSetDeviceStrip._minPrefixWidth)
            ? ''
            : (fullWidth <= available ? fullText : mainText);
        final support = _OcptOnSetStripSupport(
          strip: strip,
          prefix: prefix,
          prefixWidth: available,
          isNumberWhole: supportWidth >= supportFixed,
          markStyle: markStyle,
          micText: micText,
        );
        if (!isCamera) {
          return SizedBox(height: metrics.small, child: support);
        }

        // Stacked, the lens keeps its words: the body shares its line while what follows its name
        // stays readable there, and takes a line of its own otherwise.
        final isPaired = isOneLine || bodyNarrowest + metrics.gap + lensWidth <= width;
        final bodyControl = SizedBox(
          width: isOneLine
              ? bodyNatural
              : math.min(bodyNatural, isPaired ? width - metrics.gap - lensWidth : width),
          child: _OcptOnSetStripBody(
            strip: strip,
            name: bodyName,
            suffix: bodySuffix,
            color: bodyMark?.color,
            style: bodyStyle,
            isEmpty: body == null,
          ),
        );
        final lensControl = SizedBox(
          width: math.min(lensWidth, width),
          child: _OcptOnSetStripLens(
            strip: strip,
            text: lensText,
            span: lensSpan,
            isEmpty: isLensEmpty,
          ),
        );
        if (isOneLine) {
          return _OcptOnSetStripRow(
            children: [
              bodyControl,
              lensControl,
              Expanded(child: support),
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            if (isPaired)
              _OcptOnSetStripRow(children: [bodyControl, lensControl])
            else ...[
              _OcptOnSetStripRow(children: [bodyControl]),
              _OcptOnSetStripRow(children: [lensControl]),
            ],
            SizedBox(height: metrics.small, child: support),
          ],
        );
      },
    );
  }
}

/// One row of the controls of an [OcptOnSetDeviceStrip].
class _OcptOnSetStripRow extends StatelessWidget {
  /// The controls, from left to right.
  final List<Widget> children;

  /// Class constructor
  const _OcptOnSetStripRow({required this.children});

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);

    return SizedBox(
      height: metrics.small,
      child: Row(spacing: metrics.gap, children: children),
    );
  }
}

/// The control of the camera body, or its plain text when it is withheld: the name, cut when it is
/// too long, then what is said of its return, which is kept whole.
class _OcptOnSetStripBody extends StatelessWidget {
  /// The line the control belongs to.
  final OcptOnSetDeviceStrip strip;

  /// The name of the body, or the words asking for one.
  final String name;

  /// What follows the name, or null.
  final String? suffix;

  /// The colour of the words, or null for the control's own.
  final Color? color;

  /// The style the line measured the words in.
  final TextStyle style;

  /// Whether no body is mounted.
  final bool isEmpty;

  /// Class constructor
  const _OcptOnSetStripBody({
    required this.strip,
    required this.name,
    required this.suffix,
    required this.color,
    required this.style,
    required this.isEmpty,
  });

  /// Build the control, or its plain text when it is withheld.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final ink = color ?? (isEmpty ? theme.colorScheme.onSurfaceVariant : null);
    final words = style.copyWith(color: ink);
    final ending = suffix;
    final content = LayoutBuilder(
      builder: (context, constraints) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_outlined, size: 16, color: ink),
          SizedBox(width: metrics.gap),
          Flexible(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: words),
          ),
          if (ending != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(0, constraints.maxWidth - 16 - metrics.gap),
              ),
              child: Text(ending, maxLines: 1, overflow: TextOverflow.ellipsis, style: words),
            ),
        ],
      ),
    );
    final label = isEmpty ? name : Tr.of(context).onSetStripBodySemantics('$name${ending ?? ''}');
    final onPressed = strip.onCameraBodyRequested;
    if (onPressed == null) {
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: Align(alignment: Alignment.centerLeft, child: content),
      );
    }

    return OcptOnSetControl(
      onPressed: onPressed,
      look: isEmpty ? OcptOnSetControlLook.dashed : OcptOnSetControlLook.resting,
      height: metrics.small,
      padding: const EdgeInsets.symmetric(horizontal: OcptOnSetDeviceStrip._padding),
      tooltip: label,
      child: content,
    );
  }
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
