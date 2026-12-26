// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_script_reader.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// The height of the sheet when it opens, in logical pixels: its header, its text and its footer.
const double ocptOnSetTextSheetShortHeight = 360;

/// The short sheet over the shot area that shows the text of the episode, open on the passage of
/// the shot shown.
///
/// Its header names the sequence being read, which changes as the text scrolls, and holds the
/// cross; dragging the header up grows the sheet to the full height it is given. Its footer holds,
/// at the left, the chip taking back to the passage, shown only while the passage is out of view,
/// and, at the right, the button noting a change of the text, which is absent (not greyed) when
/// [onTextChangeRequested] is null. The sheet reads the text and writes nothing.
class OcptOnSetTextSheet extends StatefulWidget {
  /// The text of the episode, with the passage marked.
  final OcptOnSetScript script;

  /// The id of the shot whose text is read, or null for none: the reader opens again on the passage
  /// when it changes, and stays where it was scrolled to when only the text does.
  final String? shotId;

  /// The words over the passage and on the chip taking back to it (`Shot 2/3`), or null for a shot
  /// the text does not number.
  final String? shotLabel;

  /// The line saying why there is no passage (the shot is attached to none, its sequence is gone),
  /// or null when there is one, or the episode is empty.
  final String? stateLine;

  /// The line shown in place of the text when the episode holds none.
  final String emptyLine;

  /// Called to note a change of the text, or null to withhold the button.
  final VoidCallback? onTextChangeRequested;

  /// Called when the sheet is closed, or null for a sheet that is a column of the mode and never
  /// closes.
  final VoidCallback? onClosed;

  /// Whether the sheet fills the height it is given, as a side drawer or a column does, rather
  /// than opening short and being dragged taller.
  final bool isFilling;

  /// Class constructor
  const OcptOnSetTextSheet({
    super.key,
    required this.script,
    required this.shotId,
    required this.shotLabel,
    required this.stateLine,
    required this.emptyLine,
    required this.onTextChangeRequested,
    required this.onClosed,
    this.isFilling = false,
  });

  /// Create the state holding the height of the sheet and where the text is read.
  @override
  State<OcptOnSetTextSheet> createState() => _OcptOnSetTextSheetState();
}

/// The state of [OcptOnSetTextSheet]: how tall it is dragged to, the sequence being read and
/// whether the passage is on screen.
class _OcptOnSetTextSheetState extends State<OcptOnSetTextSheet> {
  /// How tall the sheet is dragged to.
  double _height = ocptOnSetTextSheetShortHeight;

  /// The position of the sequence being read.
  int _sequenceIndex = 0;

  /// Whether the passage is on screen.
  bool _isPassageInView = true;

  /// How far the header was dragged down during the current drag, in logical pixels.
  double _dragged = 0;

  /// The most height the sheet is given, as of the last build.
  double _maxHeight = ocptOnSetTextSheetShortHeight;

  /// The height the sheet is drawn at, as of the last build.
  double _shownHeight = ocptOnSetTextSheetShortHeight;

  /// The requests of scrolling back to the passage.
  final ValueNotifier<int> _passageRequests = ValueNotifier(0);

  /// Build the sheet as a [SizedBox] of the height it is dragged to.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final script = widget.script;
    final heading = script.sequences.isEmpty
        ? tr.onSetTextAccess
        : script.sequences[math.min(_sequenceIndex, script.sequences.length - 1)].heading;
    final label = widget.shotLabel;
    final hasChip = script.passageItemIndex != null && !_isPassageInView && label != null;
    OcptSheetScope.maybeOf(context)
      ?..register(widget.onClosed)
      ..drag = OcptSheetDrag(onUpdated: _dragUpdated, onEnded: _dragEnded);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : ocptOnSetTextSheetShortHeight;
        final height = widget.isFilling
            ? maxHeight
            : math.max(math.min(ocptOnSetTextSheetShortHeight, maxHeight), _height);
        _maxHeight = maxHeight;
        _shownHeight = height;

        return SizedBox(
          height: height,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => _dragged = 0,
                  onVerticalDragUpdate: (details) => _dragUpdated(details.delta.dy),
                  onVerticalDragEnd: (details) =>
                      _dragEnded(_dragged, details.velocity.pixelsPerSecond.dy),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: metrics.medium),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16, right: 12),
                      child: Theme(
                        data: theme.copyWith(
                          iconButtonTheme: IconButtonThemeData(
                            style: ocptOnSetSquareButtonStyle(
                              theme.colorScheme,
                              side: OcptOnSetMetrics.of(context).small,
                            ).merge(theme.iconButtonTheme.style),
                          ),
                        ),
                        child: Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Text(
                                heading,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            if (widget.onClosed != null)
                              IconButton(
                                tooltip: tr.onSetSheetCloseTooltip,
                                onPressed: widget.onClosed,
                                icon: const Icon(Icons.close),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.stateLine != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.stateLine!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: script.items.isEmpty
                      ? Center(child: Text(widget.emptyLine))
                      : OcptOnSetScriptReader(
                          key: ValueKey(widget.shotId),
                          script: script,
                          passageLabel: label,
                          passageRequests: _passageRequests,
                          onViewChanged: (view) => setState(() {
                            _sequenceIndex = view.sequenceIndex;
                            _isPassageInView = view.isPassageInView;
                          }),
                        ),
                ),
                if (hasChip || widget.onTextChangeRequested != null)
                  OcptOnSetSheetFooter(
                    child: SizedBox(
                      height: metrics.medium,
                      child: Row(
                        spacing: metrics.gap,
                        mainAxisAlignment: hasChip
                            ? MainAxisAlignment.spaceBetween
                            : MainAxisAlignment.end,
                        children: [
                          if (hasChip)
                            Flexible(
                              child: SizedBox(
                                height: metrics.small,
                                child: OutlinedButton.icon(
                                  onPressed: () => _passageRequests.value++,
                                  icon: const Icon(Icons.vertical_align_top),
                                  label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                          if (widget.onTextChangeRequested != null)
                            Flexible(
                              flex: 2,
                              child: SizedBox(
                                height: metrics.medium,
                                child: FilledButton(
                                  onPressed: widget.onTextChangeRequested,
                                  child: Text(
                                    tr.onSetScriptNoteTextChange,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ocptOnSetBoldLabel,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Follow the finger dragging the handle or the heading by [dy], down being positive: the sheet
  /// grows when pulled up and shrinks when pushed down.
  void _dragUpdated(double dy) {
    _dragged += dy;
    if (!widget.isFilling) {
      setState(() => _height = math.min(_maxHeight, _shownHeight - dy));
    }
  }

  /// Settle a drag that dragged down [dragged] in all and left at [velocity]: only a sheet at its
  /// short height is put away.
  void _dragEnded(double dragged, double velocity) {
    final isShort = _height <= ocptOnSetTextSheetShortHeight;
    final isFast = velocity >= OcptSheetDragZone.closeVelocity;
    if (!widget.isFilling && isShort && (dragged >= OcptSheetDragZone.closeDistance || isFast)) {
      OcptSheetScope.maybeOf(context)?.close();
    }
    _dragged = 0;
  }

  /// Release the notifier.
  @override
  void dispose() {
    _passageRequests.dispose();
    super.dispose();
  }
}
