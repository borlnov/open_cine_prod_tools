// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_coverage_anchor.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_display.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_script_word_items.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_dual_dialogue_pair.dart';

/// The alpha applied to [ColorScheme.primary] for text covered by the shot being edited: strong
/// enough to read at a glance, on the simulated paper sheet, as "this shot films this text".
const double _ocptOwnCoverageAlpha = 0.30;

/// The alpha applied to [ColorScheme.primary] for text covered by another shot: a faint wash, the
/// `Also covered by` caption under the block being what names the shots covering it.
const double _ocptOtherCoverageAlpha = 0.10;

/// The vertical padding of a clickable word's own box, in logical pixels.
///
/// This is what makes the whole band around a word clickable rather than only the glyphs
/// themselves, and what makes a covered range read as one continuous highlight: each word's box
/// carries the whitespace that follows it, so two consecutive covered words leave no gap between
/// their two bands.
const double _ocptWordVerticalPadding = 2;

/// The space kept around the sequence on a phone, where the printed page's own margins are
/// dropped, in logical pixels.
const double _ocptCompactSheetPadding = 16;

/// The colour of the dual-dialogue `^` a cue shows after its name when its speech is not set
/// beside another: dimmed, and no click target, since it is no word.
const Color _ocptDualMarkerColor = Colors.black38;

/// The dialog a shot's scenario coverage is selected in: the sequence typeset on a simulated paper
/// sheet, in Courier Prime at its true screenplay indents, every word clickable.
///
/// On a phone the dialog fills the screen, the sheet drops its printed margins, every indent from
/// the action is scaled by `OcptEditorPreviewLayout.compactLayoutScale`, a box takes what is left
/// of the line up to its printed width and a dual dialogue is stacked, as the breakdown script
/// does.
///
/// The right dock only ever *shows* what a shot covers (`OcptShotCoverageSummary`); the selecting
/// happens here, where there is room to read the sequence and to click comfortably. The
/// interaction is the same three-state one the bloc owns (see
/// `OcptShotListCoverageWordClickedEvent`): a first click marks the start of a range, a second one
/// closes it wherever it lands — a range may run from one block into another — and a click on
/// already-covered text removes the range covering it.
///
/// Purely presentational, like every other widget of this mode: it renders [layout] and the range
/// lists it is given and reports every click upward. The mode is what keeps it in step with the
/// bloc, rebuilding it as ranges are recorded.
class OcptShotCoverageDialog extends StatelessWidget {
  /// The shot's `OcptShot.code`, shown in the dialog's title.
  final String shotCode;

  /// The sequence's heading, shown under the title.
  final String sequenceHeading;

  /// The sequence, laid out into blocks and words.
  final OcptScriptWordLayout layout;

  /// The page setup the sheet is typeset with, so the sequence reads exactly as it does in the
  /// screenplay mode's own preview.
  final OcptPageSetup pageSetup;

  /// The edited shot's own coverage ranges.
  final List<OcptShotCoverageRange> ownRanges;

  /// Every other shot's coverage ranges of this scene, keyed by that shot's code.
  final Map<String, List<OcptShotCoverageRange>> otherShotsRanges;

  /// The first word clicked of a range currently being drawn, or null while none is.
  final OcptShotCoverageAnchor? pendingAnchor;

  /// Called with a clicked word's own scene-relative start/end offsets — exactly what
  /// `OcptShotListCoverageWordClickedEvent` carries.
  final void Function(int wordStartOffset, int wordEndOffset) onWordTapped;

  /// Called when the `Clear all` action is clicked.
  final VoidCallback onClearAll;

  /// Called to cancel [pendingAnchor] — exactly what `OcptShotListCoverageAnchorCancelledEvent`
  /// backs — by `Escape` while an anchor is pending, a click on empty space in the sheet below, or
  /// either of the dialog's own close actions.
  final VoidCallback onAnchorCancelled;

  /// Get the total number of words across every block of [layout], the denominator of the footer's
  /// `N words covered of M` counter.
  int get _totalWordCount => layout.blocks.fold(0, (total, block) => total + block.words.length);

  /// Class constructor
  const OcptShotCoverageDialog({
    super.key,
    required this.shotCode,
    required this.sequenceHeading,
    required this.layout,
    required this.pageSetup,
    required this.ownRanges,
    required this.otherShotsRanges,
    required this.pendingAnchor,
    required this.onWordTapped,
    required this.onClearAll,
    required this.onAnchorCancelled,
  });

  /// Build the shot coverage dialog as a [Focus].
  @override
  Widget build(BuildContext context) {
    final previewLayout = OcptEditorPreviewLayout(metrics: pageSetup.toMetrics());
    final media = MediaQuery.sizeOf(context);
    final isPhone = ocptIsPhoneWidth(media.width);
    final content = _OcptShotCoverageContent(
      dialog: this,
      previewLayout: previewLayout,
      isPhone: isPhone,
    );

    return Focus(
      // Nothing in the dialog otherwise requests focus (there is no text field to autofocus, as
      // the breakdown tag popover's own equivalent `Focus` relies on), so this claims it itself —
      // with no focused descendant, a key event would never reach an `onKeyEvent` that isn't
      // itself part of the focus chain.
      autofocus: true,
      // Only consumes `Escape` while an anchor is pending, cancelling it instead of letting the
      // key reach the modal route's own `Escape`-closes-the-dialog handling; with no anchor
      // pending it is left ignored, so that default behaviour still fires.
      onKeyEvent: (node, event) {
        if (pendingAnchor != null &&
            event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          onAnchorCancelled();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: isPhone
          ? Dialog.fullscreen(child: SafeArea(child: content))
          : Dialog(
              child: SizedBox(
                width: previewLayout.pageWidth + 48,
                height: media.height * 0.85,
                child: content,
              ),
            ),
    );
  }
}

/// The dialog's header, sheet and footer.
class _OcptShotCoverageContent extends StatelessWidget {
  /// The dialog this content is drawn for.
  final OcptShotCoverageDialog dialog;

  /// The pixel geometry the sheet is typeset with.
  final OcptEditorPreviewLayout previewLayout;

  /// Whether the content is laid out for a phone.
  final bool isPhone;

  /// Class constructor
  const _OcptShotCoverageContent({
    required this.dialog,
    required this.previewLayout,
    required this.isPhone,
  });

  /// Build the header, the sheet and the footer as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final wordsCovered = tr.shotListCoverageWordsCovered(
      dialog.layout.countCoveredWords(dialog.ownRanges),
      dialog._totalWordCount,
    );
    final rangesCount = tr.shotListCoverageRangesCount(
      dialog.layout.rangesInReadingOrder(dialog.ownRanges).length,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr.shotListCoverageDialogTitle(dialog.shotCode),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      dialog.sequenceHeading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                tooltip: tr.shotListCoverageDialogCloseAction,
                onPressed: _cancelAnchorAndClose,
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: theme.extension<OcptSpecificColors>()!.previewBackdrop,
            child: GestureDetector(
              // A tap that lands on a word is claimed by that word's own, nested
              // `GestureDetector` first (hit-tested, and so added to the gesture arena,
              // before this one): this only ever sees a tap on the sheet's empty space.
              onTap: dialog.pendingAnchor == null ? null : dialog.onAnchorCancelled,
              behavior: HitTestBehavior.opaque,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: _OcptShotCoverageSheet(
                    layout: dialog.layout,
                    previewLayout: previewLayout,
                    isPhone: isPhone,
                    ownRanges: dialog.ownRanges,
                    otherShotsRanges: dialog.otherShotsRanges,
                    pendingAnchor: dialog.pendingAnchor,
                    onWordTapped: dialog.onWordTapped,
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dialog.pendingAnchor == null
                    ? tr.shotListCoverageHintNoAnchor
                    : tr.shotListCoverageHintPendingAnchor,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 6),
              if (isPhone) ...[
                Text("$wordsCovered · $rangesCount", style: theme.textTheme.bodySmall),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: _buildActions(tr)),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text("$wordsCovered · $rangesCount", style: theme.textTheme.bodySmall),
                    ),
                    ..._buildActions(tr),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Get the footer's two actions.
  List<Widget> _buildActions(Tr tr) => [
    TextButton(onPressed: dialog.onClearAll, child: Text(tr.shotListCoverageClearAllAction)),
    const SizedBox(width: 8),
    FilledButton(
      onPressed: _cancelAnchorAndClose,
      child: Text(tr.shotListCoverageDialogCloseAction),
    ),
  ];

  /// Cancel the pending anchor, if there is one, then close the dialog through
  /// `OcptRouterManager` — what the × close button and the footer's own close button both do.
  void _cancelAnchorAndClose() {
    if (dialog.pendingAnchor != null) {
      dialog.onAnchorCancelled();
    }
    globalGetIt().get<OcptRouterManager>().pop();
  }
}

/// The simulated paper sheet the sequence is typeset on: white, at the page setup's own width, each
/// block indented and capped at its element's screenplay geometry, exactly as the screenplay mode's
/// own preview lays the same text out.
class _OcptShotCoverageSheet extends StatelessWidget {
  /// The sequence laid out into blocks and words.
  final OcptScriptWordLayout layout;

  /// The pixel geometry the sheet is typeset with.
  final OcptEditorPreviewLayout previewLayout;

  /// The edited shot's own coverage ranges.
  final List<OcptShotCoverageRange> ownRanges;

  /// Every other shot's coverage ranges of this scene, keyed by that shot's code.
  final Map<String, List<OcptShotCoverageRange>> otherShotsRanges;

  /// The first word clicked of a range currently being drawn, or null while none is.
  final OcptShotCoverageAnchor? pendingAnchor;

  /// Called with a clicked word's own scene-relative start/end offsets.
  final void Function(int wordStartOffset, int wordEndOffset) onWordTapped;

  /// Whether the sheet is laid out for a phone.
  final bool isPhone;

  /// Class constructor
  const _OcptShotCoverageSheet({
    required this.layout,
    required this.previewLayout,
    required this.isPhone,
    required this.ownRanges,
    required this.otherShotsRanges,
    required this.pendingAnchor,
    required this.onWordTapped,
  });

  /// Get the distance from the sheet's left edge to where [element]'s text starts: the printed
  /// page's own, or on a phone, where the margins are dropped, the reduced indent from the action.
  double indentOf(FountainElementLayout element) {
    if (!isPhone) {
      return previewLayout.indentOf(element);
    }
    final fromAction = element.leftIndentColumns - previewLayout.metrics.action.leftIndentColumns;

    return _ocptCompactSheetPadding +
        math.max(0, fromAction) *
            previewLayout.glyphWidth *
            OcptEditorPreviewLayout.compactLayoutScale;
  }

  /// Get the codes of the other shots covering part of the blocks at [indices], in shot order.
  List<String> otherCodesOf(Iterable<int> indices) => [
    for (final entry in otherShotsRanges.entries)
      if (indices.any((i) => layout.rangesIn(layout.blocks[i], entry.value).isNotEmpty)) entry.key,
  ];

  /// Build the shot coverage sheet as a [Material].
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 2,
    borderRadius: BorderRadius.circular(3),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: isPhone ? double.infinity : previewLayout.pageWidth,
      child: Padding(
        padding: EdgeInsets.only(
          top: isPhone ? _ocptCompactSheetPadding : previewLayout.marginTop,
          bottom: isPhone ? _ocptCompactSheetPadding : previewLayout.marginBottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in ocptScriptWordItemsOf(
              layout: layout,
              metrics: previewLayout.metrics,
              allowSideBySide: !isPhone,
            ))
              if (item.right == null)
                _OcptShotCoverageSheetBlock(sheet: this, index: item.left.first)
              else
                OcptDualDialoguePair(
                  footer: _OcptShotCoveragePairCaption(
                    codes: otherCodesOf([...item.left, ...?item.right]),
                    indent: previewLayout.indentOf(
                      previewLayout.metrics.dualDialogue!.leftDialogue,
                    ),
                  ),
                  bottomSpacing: _isFollowedByBlankLine(layout, item.right!.last)
                      ? previewLayout.blockSpacing
                      : 0,
                  left: [
                    for (final i in item.left)
                      _OcptShotCoverageSheetBlock(
                        sheet: this,
                        index: i,
                        side: layout.blocks[i].dualSide,
                        endsColumn: i == item.left.last,
                      ),
                  ],
                  right: [
                    for (final i in item.right!)
                      _OcptShotCoverageSheetBlock(
                        sheet: this,
                        index: i,
                        side: layout.blocks[i].dualSide,
                        endsColumn: i == item.right!.last,
                      ),
                  ],
                ),
          ],
        ),
      ),
    ),
  );
}

/// The `Also covered by` caption set under a whole dual-dialogue pair, which keeps the rows of its
/// two columns in step, or nothing when no other shot covers any of its blocks.
class _OcptShotCoveragePairCaption extends StatelessWidget {
  /// The codes of the other shots covering part of the pair.
  final List<String> codes;

  /// The distance from the page's left edge to where the caption starts, in logical pixels.
  final double indent;

  /// Class constructor
  const _OcptShotCoveragePairCaption({required this.codes, required this.indent});

  /// Build the caption as a [Padding], or an empty box when [codes] is empty.
  @override
  Widget build(BuildContext context) {
    if (codes.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Text(
        Tr.of(context).shotListCoverageAlsoCoveredBy(codes.join(" · ")),
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }
}

/// Tell whether the source leaves a blank line between [layout]'s block at [index] and the next.
bool _isFollowedByBlankLine(OcptScriptWordLayout layout, int index) =>
    index + 1 < layout.blocks.length &&
    layout.blocks[index + 1].startOffset - layout.blocks[index].endOffset > 1;

/// One block of the sheet: its words, each clickable, at the block's own screenplay indent, width
/// and alignment, followed by the `Also covered by` caption when another shot covers part of it.
class _OcptShotCoverageSheetBlock extends StatelessWidget {
  /// The sheet the block belongs to, whose fields every block is rendered with.
  final _OcptShotCoverageSheet sheet;

  /// The index of the block in [OcptScriptWordLayout.blocks].
  final int index;

  /// The column of a dual-dialogue pair the block is set in, or null when it is rendered on its
  /// own: a cue closed by `^` then shows the marker, dimmed, after its name.
  final FountainDualDialogueSide? side;

  /// Whether the block ends a column of a pair: the pair carries the space under it once, so
  /// nothing is left under the block itself.
  final bool endsColumn;

  /// Get the layout the block belongs to.
  OcptScriptWordLayout get layout => sheet.layout;

  /// Get the block rendered.
  OcptScriptWordBlock get block => layout.blocks[index];

  /// Get the pixel geometry the sheet is typeset with.
  OcptEditorPreviewLayout get previewLayout => sheet.previewLayout;

  /// Get the edited shot's own coverage ranges.
  List<OcptShotCoverageRange> get ownRanges => sheet.ownRanges;

  /// Get every other shot's coverage ranges of this scene, keyed by that shot's code.
  Map<String, List<OcptShotCoverageRange>> get otherShotsRanges => sheet.otherShotsRanges;

  /// Get the first word clicked of a range currently being drawn, or null while none is.
  OcptShotCoverageAnchor? get pendingAnchor => sheet.pendingAnchor;

  /// Get the callback told a clicked word's own scene-relative start/end offsets.
  void Function(int wordStartOffset, int wordEndOffset) get onWordTapped => sheet.onWordTapped;

  /// Tell whether the source leaves a blank line between this block and the next one, which is the
  /// only place the sheet leaves a vertical gap. The raw mode's paper preview only ever leaves a
  /// blank line where the source has one: consecutive lines of an action paragraph, and the
  /// cue/parenthetical/dialogue lines of one dialogue block, flow on without a gap. Two adjacent
  /// source lines are one character apart (their own newline); anything wider is a blank line.
  bool get isFollowedByBlankLine => !endsColumn && _isFollowedByBlankLine(layout, index);

  /// Get the screenplay layout box [block]'s own line type is typeset in.
  ///
  /// The types that are never printed (a section, a synopsis, a page break — and the blank lines
  /// the layout has no block for at all) have no box of their own: they borrow the action box, so
  /// a sequence carrying one still reads as a paragraph rather than disappearing.
  FountainElementLayout get _elementLayout =>
      previewLayout.metrics.elementOf(block.type, side: side);

  /// Get the horizontal alignment [block]'s element is typeset with.
  TextAlign get _textAlign => switch (_elementLayout.alignment) {
    FountainLayoutAlignment.center => TextAlign.center,
    FountainLayoutAlignment.right => TextAlign.right,
    FountainLayoutAlignment.left => TextAlign.left,
  };

  /// Class constructor
  const _OcptShotCoverageSheetBlock({
    required this.sheet,
    required this.index,
    this.side,
    this.endsColumn = false,
  });

  /// Build the shot coverage sheet block as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    final element = _elementLayout;
    final printStyle = FountainPrintStyle.of(block.type);
    final baseStyle = TextStyle(
      fontFamily: OcptEditorPreviewLayout.fontFamily,
      fontSize: OcptEditorPreviewLayout.baseFontSize,
      height: previewLayout.lineHeightFactor,
      color: Colors.black,
      fontWeight: printStyle.isBold ? FontWeight.bold : null,
      fontStyle: printStyle.isItalic ? FontStyle.italic : null,
    );

    final displayRuns = ocptFountainWordDisplayRuns(block);

    // A block in a pair column has no caption of its own: the pair's one sits under both columns,
    // which keeps the rows of the two columns in step.
    final otherCodes = side == null ? sheet.otherCodesOf([index]) : const <String>[];

    return Padding(
      padding: EdgeInsets.only(bottom: isFollowedByBlankLine ? previewLayout.blockSpacing : 0),
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.only(
            left: sheet.indentOf(element),
            right: sheet.isPhone ? _ocptCompactSheetPadding : 0,
          ),
          child: SizedBox(
            width: previewLayout.widthOf(element),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      for (var i = 0; i < block.words.length; i++)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: _OcptScriptWord(
                            runs: displayRuns[i],
                            isUppercase: ocptFountainBlockPrintsUppercase(block),
                            style: baseStyle,
                            state: _stateOf(block.words[i]),
                            onTap: () =>
                                onWordTapped(block.words[i].startOffset, block.words[i].endOffset),
                          ),
                        ),
                      if (side == null && ocptFountainCueHasDualMarker(block))
                        TextSpan(
                          text: "^",
                          style: baseStyle.copyWith(color: _ocptDualMarkerColor),
                        ),
                    ],
                  ),
                  style: baseStyle,
                  textAlign: _textAlign,
                ),
                if (otherCodes.isNotEmpty)
                  Text(
                    tr.shotListCoverageAlsoCoveredBy(otherCodes.join(" · ")),
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tell how [word] is currently painted: the anchor of a range being drawn wins over every
  /// coverage,
  /// and this shot's own coverage wins over another shot's.
  _OcptScriptWordState _stateOf(OcptScriptWord word) {
    if (pendingAnchor?.wordStartOffset == word.startOffset) {
      return _OcptScriptWordState.anchor;
    }
    if (layout.isWordCovered(word, ownRanges)) {
      return _OcptScriptWordState.own;
    }
    if (otherShotsRanges.values.any((ranges) => layout.isWordCovered(word, ranges))) {
      return _OcptScriptWordState.other;
    }

    return _OcptScriptWordState.plain;
  }
}

/// How one word of the sheet is painted.
enum _OcptScriptWordState {
  /// Covered by no shot at all: plain paper text.
  plain,

  /// Covered by the shot being edited: a strong accent band.
  own,

  /// Covered by another shot, but not by this one: a faint accent wash.
  other,

  /// The first word clicked of a range currently being drawn: the accent itself, so it is
  /// unmistakably the click the next one closes.
  anchor,
}

/// One clickable word of the sheet, painted per its [state], its whole box (the glyphs, the
/// whitespace that follows them and [_ocptWordVerticalPadding] above and below) being the click
/// target.
///
/// The word is drawn from its printed display [runs] rather than from the source text it covers,
/// so the Fountain markers around it (`*italic*`, a forced line's leading character, a heading's
/// `#N#`) are resolved into real emphasis instead of being shown — exactly as the raw mode's paper
/// preview resolves them. The offsets the click reports are the source ones all the same, markers
/// included.
class _OcptScriptWord extends StatelessWidget {
  /// The word's printed runs, whitespace and inline emphasis included.
  final List<OcptFountainDisplayRun> runs;

  /// Whether the element this word belongs to prints upper-cased.
  final bool isUppercase;

  /// The paper text style the word is typeset in, before its own runs' emphasis.
  final TextStyle style;

  /// How the word is currently painted.
  final _OcptScriptWordState state;

  /// Called when the word is clicked.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptScriptWord({
    required this.runs,
    required this.isUppercase,
    required this.style,
    required this.state,
    required this.onTap,
  });

  /// Build the script word as a [MouseRegion].
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = colorScheme.primary;

    final background = switch (state) {
      _OcptScriptWordState.plain => null,
      _OcptScriptWordState.own => accent.withValues(alpha: _ocptOwnCoverageAlpha),
      _OcptScriptWordState.other => accent.withValues(alpha: _ocptOtherCoverageAlpha),
      _OcptScriptWordState.anchor => accent,
    };
    final baseStyle = state == _OcptScriptWordState.anchor
        ? style.copyWith(color: colorScheme.onPrimary)
        : style;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          color: background,
          padding: const EdgeInsets.symmetric(vertical: _ocptWordVerticalPadding),
          child: Text.rich(
            TextSpan(
              children: [
                for (final run in runs)
                  TextSpan(
                    text: isUppercase ? run.text.toUpperCase() : run.text,
                    style: _styleOf(run.style, baseStyle),
                  ),
              ],
            ),
            style: baseStyle,
          ),
        ),
      ),
    );
  }

  /// Apply a run's own inline emphasis on top of [base], the element's print style having
  /// already set the base weight and slope: an `*italic*` run inside a bold scene heading prints
  /// bold-italic, exactly as it does in the paper preview and in the PDF.
  static TextStyle _styleOf(FountainInlineStyle style, TextStyle base) => switch (style) {
    FountainInlineStyle.italic => base.copyWith(fontStyle: FontStyle.italic),
    FountainInlineStyle.bold => base.copyWith(fontWeight: FontWeight.bold),
    FountainInlineStyle.boldItalic => base.copyWith(
      fontWeight: FontWeight.bold,
      fontStyle: FontStyle.italic,
    ),
    FountainInlineStyle.underline => base.copyWith(decoration: TextDecoration.underline),
    // A note never reaches here: `ocptFountainWordDisplayRuns` drops its text entirely.
    FountainInlineStyle.plain || FountainInlineStyle.note => base,
  };
}
