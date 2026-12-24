// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_run_style.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_display.dart';

/// What the reader tells about where it is scrolled to: the sequence being read, and whether any
/// of the passage of the shot shown is on screen.
typedef OcptOnSetScriptReaderView = ({int sequenceIndex, bool isPassageInView});

/// The font size of the text, in logical pixels, before the size of the mode scales it.
const double _ocptOnSetScriptFontSize = 14;

/// The height of a line, as a multiple of the font size.
const double _ocptOnSetScriptLineHeightFactor = 1.35;

/// The height reserved over the first block of the passage for its label, in logical pixels.
const double _ocptOnSetScriptLabelHeight = 18;

/// The width of the rule marking the passage, in logical pixels.
const double _ocptOnSetScriptRuleWidth = 4;

/// The alpha of the tint behind the passage.
const double _ocptOnSetScriptTintAlpha = 0.1;

/// The text of a whole episode, recomposed for the width of the screen and read in a lazy list.
///
/// Courier Prime, at the size of the mode, the names of the characters in bold. A sequence starts
/// with a heading line ([OcptOnSetMetrics.small] high), then its blocks. The passage of the shot
/// shown has a rule and a tint at its left, and its label (`Shot 2/3`) over its first block. The
/// reader opens scrolled to where [OcptOnSetScript.openingItemIndex] says, and tells the sheet that
/// holds it where it is ([onViewChanged]); [passageRequests] scrolls it back to the passage each
/// time it is incremented. It reads: it writes nothing.
class OcptOnSetScriptReader extends StatefulWidget {
  /// The text to read.
  final OcptOnSetScript script;

  /// The words over the first block of the passage (`Shot 2/3`), or null to leave it unlabelled.
  final String? passageLabel;

  /// Called with where the reader is scrolled to, each time it changes.
  final ValueChanged<OcptOnSetScriptReaderView> onViewChanged;

  /// Incremented to scroll the reader back to the passage, or null.
  final ValueNotifier<int>? passageRequests;

  /// Class constructor
  const OcptOnSetScriptReader({
    super.key,
    required this.script,
    required this.passageLabel,
    required this.onViewChanged,
    this.passageRequests,
  });

  /// Create the state holding the scroll controller.
  @override
  State<OcptOnSetScriptReader> createState() => _OcptOnSetScriptReaderState();
}

/// The state of [OcptOnSetScriptReader]: the scroll controller and the geometry of the text laid
/// out for the width it was last given.
class _OcptOnSetScriptReaderState extends State<OcptOnSetScriptReader> {
  /// The scroll controller of the list.
  final ScrollController _controller = ScrollController();

  /// The geometry the list is laid out with.
  OcptOnSetScriptGeometry? _geometry;

  /// What the geometry was computed for: the number of columns, the height of a line and the one of
  /// a heading.
  ({int columns, double lineHeight, double headingHeight})? _layout;

  /// What the sheet was last told.
  OcptOnSetScriptReaderView? _lastView;

  /// Whether the reader has scrolled to its opening position.
  bool _hasOpened = false;

  /// Listen to the scroll and to the requests of going back to the passage.
  @override
  void initState() {
    super.initState();
    _controller.addListener(_reportView);
    widget.passageRequests?.addListener(_scrollToPassage);
  }

  /// Follow another notifier of requests.
  @override
  void didUpdateWidget(OcptOnSetScriptReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.passageRequests != widget.passageRequests) {
      oldWidget.passageRequests?.removeListener(_scrollToPassage);
      widget.passageRequests?.addListener(_scrollToPassage);
    }
  }

  /// Build the list, laying the text out for the width it is given.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final fontSize = MediaQuery.textScalerOf(context).scale(_ocptOnSetScriptFontSize);
    final lineHeight = fontSize * _ocptOnSetScriptLineHeightFactor;
    final blockGap = fontSize * 0.8;
    final baseStyle = TextStyle(
      fontFamily: ocptMonospaceFontFamily,
      fontSize: fontSize,
      height: _ocptOnSetScriptLineHeightFactor,
      color: theme.colorScheme.onSurface,
    );
    final glyphWidth = _glyphWidthOf(baseStyle);

    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalPadding = 12.0;
        final textWidth = math.max(
          glyphWidth,
          constraints.maxWidth - 2 * horizontalPadding - _ocptOnSetScriptRuleWidth,
        );
        final layout = (
          columns: (textWidth / glyphWidth).floor(),
          lineHeight: lineHeight,
          headingHeight: metrics.small + blockGap,
        );
        final geometry = OcptOnSetScriptGeometry.of(
          script: widget.script,
          columns: layout.columns,
          lineHeight: layout.lineHeight,
          blockGap: blockGap,
          headingHeight: layout.headingHeight,
          startLabelHeight: widget.passageLabel == null ? 0 : _ocptOnSetScriptLabelHeight,
        );
        final viewportHeight = constraints.maxHeight;
        final previous = _geometry;
        if (previous != null && layout != _layout && _controller.hasClients) {
          _keepPlace(previous, geometry, viewportHeight);
        }
        _geometry = geometry;
        _layout = layout;
        if (!_hasOpened) {
          _hasOpened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _open());
        }

        return ListView.builder(
          controller: _controller,
          padding: EdgeInsets.only(bottom: _trailingRoomOf(geometry, viewportHeight)),
          itemCount: widget.script.items.length,
          itemExtentBuilder: (index, dimensions) => geometry.heightOf(index),
          itemBuilder: (context, index) {
            final item = widget.script.items[index];

            return switch (item) {
              final OcptOnSetScriptHeadingItem heading => _OcptOnSetScriptHeading(
                label: heading.label,
                gap: blockGap,
              ),
              final OcptOnSetScriptBlockItem block => _OcptOnSetScriptBlock(
                item: block,
                baseStyle: baseStyle,
                glyphWidth: glyphWidth,
                blockGap: blockGap,
                label: block.isPassageStart ? widget.passageLabel : null,
                horizontalPadding: horizontalPadding,
              ),
            };
          },
        );
      },
    );
  }

  /// Get the room left under the text for a list [viewportHeight] high, so that the line the reader
  /// opens at reaches the top even when little text follows it.
  double _trailingRoomOf(OcptOnSetScriptGeometry geometry, double viewportHeight) => math.max(
    0,
    viewportHeight - (geometry.totalHeight - geometry.offsetOf(widget.script.openingItemIndex)),
  );

  /// Get the offset the item at [index] is reached at, kept within what can be scrolled.
  double _reachableOffsetOf(OcptOnSetScriptGeometry geometry, int index) => _scrollableOffsetOf(
    geometry,
    geometry.offsetOf(index),
    _controller.position.viewportDimension,
  );

  /// Get [offset] kept within what a list [viewportHeight] high can scroll to.
  ///
  /// The extent is worked out from [geometry]: the one the list tells is only an estimate until its
  /// last line has been laid out, and stops short of it.
  double _scrollableOffsetOf(
    OcptOnSetScriptGeometry geometry,
    double offset,
    double viewportHeight,
  ) {
    final extent = geometry.totalHeight + _trailingRoomOf(geometry, viewportHeight);

    return math.min(offset, math.max(0, extent - viewportHeight));
  }

  /// Get the index of the item found at [offset] in [geometry].
  int _itemIndexAt(OcptOnSetScriptGeometry geometry, double offset) {
    var index = 0;
    while (index + 1 < geometry.offsets.length && geometry.offsetOf(index + 1) <= offset) {
      index++;
    }

    return index;
  }

  /// Keep the line being read at the top when the text goes from [previous] to [geometry], because
  /// its size or the width of the list changed.
  ///
  /// It runs while the list is being laid out, before its lines are, so that the text is never
  /// drawn at the former offset; the view is reported once the frame is done.
  void _keepPlace(
    OcptOnSetScriptGeometry previous,
    OcptOnSetScriptGeometry geometry,
    double viewportHeight,
  ) {
    final offset = _controller.offset;
    final index = _itemIndexAt(previous, offset);
    final height = previous.heightOf(index);
    final readShare = height <= 0 ? 0.0 : (offset - previous.offsetOf(index)) / height;
    _controller.position.correctPixels(
      _scrollableOffsetOf(
        geometry,
        geometry.offsetOf(index) + readShare * geometry.heightOf(index),
        viewportHeight,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _reportView();
      }
    });
  }

  /// Measure the width of a glyph of [style], the font being fixed-pitch.
  double _glyphWidthOf(TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: "M", style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final width = painter.width;
    painter.dispose();

    return width;
  }

  /// Scroll to the opening position, then tell where the reader is.
  void _open() {
    final geometry = _geometry;
    if (!mounted || geometry == null || !_controller.hasClients) {
      return;
    }

    _controller.jumpTo(_reachableOffsetOf(geometry, widget.script.openingItemIndex));
    _reportView();
  }

  /// Scroll back to the start of the passage.
  void _scrollToPassage() {
    final geometry = _geometry;
    final index = widget.script.passageItemIndex;
    if (geometry == null || index == null || !_controller.hasClients) {
      return;
    }

    _controller.animateTo(
      _reachableOffsetOf(geometry, index),
      duration: const Duration(milliseconds: 250),
      curve: Curves.ease,
    );
  }

  /// Tell the sheet which sequence is being read and whether the passage is on screen, when that
  /// changed.
  void _reportView() {
    final geometry = _geometry;
    final script = widget.script;
    if (geometry == null || script.items.isEmpty || !_controller.hasClients) {
      return;
    }

    final top = _controller.offset;
    final bottom = top + _controller.position.viewportDimension;
    final first = _itemIndexAt(geometry, top);
    final start = script.passageItemIndex;
    final end = script.passageEndItemIndex;
    final isPassageInView =
        start != null &&
        end != null &&
        geometry.offsetOf(start) < bottom &&
        geometry.offsetOf(end) + geometry.heightOf(end) > top;
    final view = (
      sequenceIndex: script.items[first].sequenceIndex,
      isPassageInView: isPassageInView,
    );
    if (view != _lastView) {
      _lastView = view;
      widget.onViewChanged(view);
    }
  }

  /// Stop listening and release the controller.
  @override
  void dispose() {
    widget.passageRequests?.removeListener(_scrollToPassage);
    _controller.dispose();
    super.dispose();
  }
}

/// The heading line of a sequence: one [OcptOnSetMetrics.small] high, on a lighter background.
class _OcptOnSetScriptHeading extends StatelessWidget {
  /// The words of the heading.
  final String label;

  /// The room left under the line, which the first block of the sequence does not touch.
  final double gap;

  /// Class constructor
  const _OcptOnSetScriptHeading({required this.label, required this.gap});

  /// Build the heading as a [ColoredBox] holding its words.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerHigh,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );
  }
}

/// A block of the text: its words set in Courier Prime, with the rule and the tint of the passage
/// when it belongs to it.
class _OcptOnSetScriptBlock extends StatelessWidget {
  /// The block.
  final OcptOnSetScriptBlockItem item;

  /// The style of the text, before the block's own treatment.
  final TextStyle baseStyle;

  /// The width of a glyph, which indents are counted in.
  final double glyphWidth;

  /// The space left under the block.
  final double blockGap;

  /// The label over the block, when it starts the passage.
  final String? label;

  /// The space kept at both sides of the text.
  final double horizontalPadding;

  /// Class constructor
  const _OcptOnSetScriptBlock({
    required this.item,
    required this.baseStyle,
    required this.glyphWidth,
    required this.blockGap,
    required this.label,
    required this.horizontalPadding,
  });

  /// Build the block as a [Row] of the rule and the text.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final block = item.block;
    final base = switch (block.type) {
      FountainLineType.character => baseStyle.copyWith(fontWeight: FontWeight.bold),
      FountainLineType.parenthetical ||
      FountainLineType.lyrics => baseStyle.copyWith(fontStyle: FontStyle.italic),
      _ => baseStyle,
    };
    final isUppercase = ocptFountainBlockPrintsUppercase(block);
    final runs = ocptFountainWordDisplayRuns(block).expand((word) => word);
    final textAlign = switch (block.type) {
      FountainLineType.transition => TextAlign.end,
      FountainLineType.centeredText => TextAlign.center,
      _ => TextAlign.start,
    };

    return ColoredBox(
      color: item.isPassage
          ? accent.withValues(alpha: _ocptOnSetScriptTintAlpha)
          : Colors.transparent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _ocptOnSetScriptRuleWidth,
            child: ColoredBox(color: item.isPassage ? accent : Colors.transparent),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: horizontalPadding,
                right: horizontalPadding,
                bottom: blockGap,
              ),
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minHeight: 0,
                maxHeight: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (label != null)
                      SizedBox(
                        height: _ocptOnSetScriptLabelHeight,
                        child: Text(
                          label!,
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.only(left: item.indentColumns * glyphWidth),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            for (final run in runs)
                              TextSpan(
                                text: isUppercase ? run.text.toUpperCase() : run.text,
                                style: ocptBreakdownRunStyleOf(run.style, base),
                              ),
                          ],
                          style: base,
                        ),
                        textAlign: textAlign,
                        textScaler: TextScaler.noScaling,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
