// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:flutter/rendering.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/models/rules/ocpt_wrapped_line_count.dart';

/// Convert `FountainLayoutMetrics` character-column measurements into pixels for the preview.
///
/// Screenplay layout is defined in character columns of 12-point Courier (a fixed-pitch font), so
/// the whole mapping reduces to one number: the width of a single Courier Prime glyph at the
/// preview's font size (zoom included), measured once per font size with a [TextPainter] and cached
/// in [_glyphWidthCache]. Every element indent/width is then `columns * glyphWidth`, and the page
/// itself is `pageWidthInches * pixelsPerInch` wide.
///
/// Every measurement — horizontal AND vertical — is derived from that single [pixelsPerInch]
/// scale: [lineHeight] is `pixelsPerInch / metrics.linesPerInch` rather than an arbitrary
/// `fontSize` multiple, which is what guarantees the identity
/// `marginTop + metrics.linesPerPage * lineHeight + marginBottom ≈ pageHeight` (see
/// `ocpt_editor_preview_layout_test.dart`): a page's simulated sheet is exactly as tall as
/// `linesPerPage` lines of text plus its margins, so content genuinely fills (rather than
/// overflows or under-fills) the sheet [pageHeight] describes. A previous version derived
/// [lineHeight] from `fontSize * 1.4` instead, which didn't agree with the horizontal scale: a
/// full page of `linesPerPage` lines rendered taller than [pageHeight], visibly overflowing every
/// simulated sheet.
///
/// Because the font is fixed-pitch, this class can also estimate how many lines a block wraps to
/// (greedy word wrap at the element's column width), which is what the preview uses to compute
/// the estimated scroll offset of any block without building its widget first (the preview list
/// is lazy, so an unbuilt block has no render object to `ensureVisible`).
class OcptEditorPreviewLayout {
  /// The font family the preview is typeset in, the app's one bundled fixed-pitch family.
  static const fontFamily = ocpt_theme.ocptMonospaceFontFamily;

  /// The preview's font size at 100 % zoom, in logical pixels.
  static const double baseFontSize = 13;

  /// The vertical space left between two consecutive blocks: one blank line, like the one that
  /// separates them in the Fountain source.
  static const double blockSpacingFactor = 1;

  /// The themed gap left between two consecutive simulated paper sheets, in logical pixels: the
  /// raw preview's paginated pages, the styled editor's page-sheets painter and its pagination
  /// pass all share this one value so their page boundaries agree pixel-for-pixel.
  static const double pageGap = 16;

  /// The multiplier every element's indent and box width ([indentOf]/[widthOf]) is scaled by on a
  /// compact fluid surface — a phone, or a narrow window — rather than laid out at the real,
  /// screenplay-sized indents (a character cue ≈ 3.7″ from the page's left edge) such a width has
  /// no room for.
  ///
  /// A uniform multiplier on *both* halves of every element's box keeps the desktop proportions
  /// intact at half scale: every element keeps its indent relative to every other (character
  /// further right than dialogue, further right than parenthetical, the staggered hierarchy paper
  /// has), every full-width element's right edge still lands in the same place as every other's,
  /// all of it just smaller. Chosen, not derived: every full-width element shares one desktop
  /// `indent + width` (≈585px on US Letter at [baseFontSize], well past a phone's own content
  /// width), and halving that lands at ≈293px — comfortable room inside a phone's content width
  /// without shrinking the text column to the point of wrapping every other word.
  ///
  /// Shared by the styled editor's compact stylesheet (`OcptFountainEditorStylesheet`) and the
  /// breakdown mode's own script view (`OcptBreakdownScriptView`), so the two read identically on a
  /// phone.
  static const double compactLayoutScale = 0.5;

  /// How many font sizes the glyph width cache holds before it is emptied.
  static const int _maxCachedGlyphWidths = 256;

  /// How many font sizes the rendered line height cache holds before it is emptied.
  static const int _maxCachedRenderedLineHeights = 256;

  /// The measured width of a Courier Prime glyph, cached per font size: the font is fixed-pitch,
  /// so a single glyph ("0") is representative of every column.
  static final Map<double, double> _glyphWidthCache = {};

  /// The measured height of one rendered line, cached per font size and `TextStyle.height` factor
  /// (see [renderedLineHeightAt]).
  static final Map<(double, double), double> _renderedLineHeightCache = {};

  /// The layout metrics (page size, margins, element boxes) the preview is typeset with.
  final FountainLayoutMetrics metrics;

  /// The zoom factor the page is typeset at: it scales the font size, and every other measurement
  /// follows, so the text is re-typeset sharp at the new size rather than magnified.
  final double zoom;

  /// The font size the page is typeset in, in logical pixels: [baseFontSize] times [zoom].
  final double fontSize;

  /// The width of one character column, in logical pixels.
  final double glyphWidth;

  /// Get the single pixels-per-inch scale every measurement of this class derives from,
  /// horizontally AND vertically (see class doc comment for why that matters).
  double get pixelsPerInch => metrics.charsPerInch * glyphWidth;

  /// Get the height of one text line, in logical pixels: `pixelsPerInch / metrics.linesPerInch`.
  double get lineHeight => pixelsPerInch / metrics.linesPerInch;

  /// Get the line-height factor equivalent to [lineHeight] at [fontSize], for the
  /// `TextStyle.height` of `OcptEditorPreviewBlock` and `OcptFountainEditorStylesheet`, which
  /// typeset every line on this class's grid.
  ///
  /// The text engine still rounds each laid-out line to a whole logical pixel, so a line set with
  /// this factor renders [renderedLineHeight] tall, not [lineHeight]: the two agree only when
  /// [lineHeight] happens to be a whole number.
  double get lineHeightFactor => lineHeight / fontSize;

  /// Get the height one line of text set with [lineHeightFactor] actually renders at, in logical
  /// pixels: [lineHeight] rounded the way the text engine rounds it (see [renderedLineHeightAt]).
  double get renderedLineHeight => renderedLineHeightAt(1);

  /// Get the vertical space left between two consecutive blocks, in logical pixels.
  double get blockSpacing => lineHeight * blockSpacingFactor;

  /// Get the full page width, in logical pixels.
  double get pageWidth => metrics.pageWidthInches * pixelsPerInch;

  /// Get the full page height, in logical pixels.
  double get pageHeight => metrics.pageHeightInches * pixelsPerInch;

  /// Get the left page margin, in logical pixels.
  double get marginLeft => metrics.marginLeftInches * pixelsPerInch;

  /// Get the right page margin, in logical pixels.
  double get marginRight => metrics.marginRightInches * pixelsPerInch;

  /// Get the top page margin, in logical pixels.
  double get marginTop => metrics.marginTopInches * pixelsPerInch;

  /// Get the bottom page margin, in logical pixels.
  double get marginBottom => metrics.marginBottomInches * pixelsPerInch;

  /// Class constructor
  OcptEditorPreviewLayout({required this.metrics, this.zoom = 1})
    : fontSize = baseFontSize * zoom,
      glyphWidth = _measureGlyphWidth(baseFontSize * zoom);

  /// Get the height one line of text renders at, in logical pixels, when it is set at [fontScale]
  /// times [fontSize] with [lineHeightFactor].
  ///
  /// The text engine lays every line out at a whole number of logical pixels, so a line asked to
  /// be [lineHeight] times [fontScale] tall comes out rounded, and stacked lines add up the
  /// rounded height, never the fractional one. Anything summing rendered lines to find where text
  /// lands, as the styled editor's pagination does from page to page, has to sum this value:
  /// summing [lineHeight] instead lets the rounding error of every line pile up, until the page
  /// breaks visibly drift off the sheets painted behind them. Measured with a [TextPainter] rather
  /// than assumed, and cached like [glyphWidth].
  double renderedLineHeightAt(double fontScale) =>
      _measureRenderedLineHeight(fontSize * fontScale, lineHeightFactor);

  /// Get the distance from the page's left edge to where [element]'s text starts, in logical
  /// pixels.
  double indentOf(FountainElementLayout element) => element.leftIndentColumns * glyphWidth;

  /// Get the maximum width available to [element]'s text before it wraps, in logical pixels.
  double widthOf(FountainElementLayout element) => element.maxWidthColumns * glyphWidth;

  /// Estimate the rendered height of [block], in logical pixels, including the trailing
  /// [blockSpacing].
  ///
  /// The estimate is based on a greedy word wrap at each element's column width, which matches
  /// what the fixed-pitch rendering does for all but pathological inputs; it's used to compute
  /// scroll targets, where being within a line or two is more than enough.
  double estimateBlockHeight(FountainBlock block) =>
      estimatedLineCount(block) * lineHeight + blockSpacing;

  /// Estimate how many rendered lines [block] spans, wrapping included.
  ///
  /// Used both by [estimateBlockHeight] (scroll-sync offset estimation) and by page-simulation
  /// pagination, which buckets blocks/nodes into pages by comparing a running sum of this count
  /// against [FountainLayoutMetrics.linesPerPage].
  int estimatedLineCount(FountainBlock block) => switch (block) {
    FountainSceneHeading(:final headingText, :final sceneNumber) => wrappedLineCount(
      sceneNumber == null ? headingText : "$sceneNumber. $headingText",
      metrics.sceneHeading.maxWidthColumns,
    ),
    FountainActionBlock(:final lines) => _sumOfWrappedLines(lines, metrics.action.maxWidthColumns),
    final FountainDialogueGroup group => _dialogueLineCount(group),
    FountainTransition(:final text) => wrappedLineCount(text, metrics.transition.maxWidthColumns),
    FountainCenteredText(:final text) => wrappedLineCount(
      text,
      metrics.centeredText.maxWidthColumns,
    ),
    FountainLyrics(:final lines) => _sumOfWrappedLines(lines, metrics.lyrics.maxWidthColumns),
    FountainPageBreak() => 1,
    // Never printed (filtered out by [printableBlocks]) or never top-level (character cues,
    // parentheticals and dialogue lines only live inside a dialogue group).
    _ => 0,
  };

  /// Estimate how many rendered lines [item] spans: its block's count, or, for a pair set side by
  /// side, the taller of its two columns, each wrapped at its own column's width.
  int estimatedItemLineCount(OcptEditorPreviewItem item) {
    final right = item.rightBlock;
    if (right == null) {
      return estimatedLineCount(item.block);
    }
    final leftLines = _dialogueLineCount(
      item.block as FountainDialogueGroup,
      side: FountainDualDialogueSide.left,
    );
    final rightLines = _dialogueLineCount(right, side: FountainDualDialogueSide.right);

    return leftLines > rightLines ? leftLines : rightLines;
  }

  /// Estimate the rendered height of [item], in logical pixels, including the trailing
  /// [blockSpacing].
  double estimateItemHeight(OcptEditorPreviewItem item) =>
      estimatedItemLineCount(item) * lineHeight + blockSpacing;

  /// Group the printed blocks of [document] ([printableBlocks]) into the items the preview
  /// renders, in source order.
  ///
  /// Two blocks forming a dual-dialogue pair ([fountainPrintableDualDialoguePairs], found over the
  /// whole document, so that a note or a section between two speeches breaks it) make one item set
  /// side by side, unless the page has no room for two columns
  /// ([FountainLayoutMetrics.dualDialogue] is null) or the pair is taller than a page: then both
  /// stay ordinary dialogue, stacked. Every other block, an orphan `^` included, is an item of its
  /// own.
  List<OcptEditorPreviewItem> groupItems(FountainDocument document) {
    final blocks = printableBlocks(document);
    final rightOf = {
      if (metrics.dualDialogue != null)
        for (final pair in fountainPrintableDualDialoguePairs(document.blocks))
          pair.left: pair.right,
    };
    final items = <OcptEditorPreviewItem>[];
    var index = 0;
    while (index < blocks.length) {
      final rightIndex = rightOf[index];
      final item = rightIndex == null
          ? OcptEditorPreviewItem(blockIndex: index, block: blocks[index])
          : OcptEditorPreviewItem(
              blockIndex: index,
              block: blocks[index],
              rightBlockIndex: rightIndex,
              rightBlock: blocks[rightIndex] as FountainDialogueGroup,
            );
      if (rightIndex != null && estimatedItemLineCount(item) > metrics.linesPerPage) {
        items.add(OcptEditorPreviewItem(blockIndex: index, block: blocks[index]));
        items.add(OcptEditorPreviewItem(blockIndex: rightIndex, block: blocks[rightIndex]));
      } else {
        items.add(item);
      }
      index += rightIndex == null ? 1 : 2;
    }

    return items;
  }

  /// Estimate how many rendered lines [group] spans, in the column of [side] when it is given.
  int _dialogueLineCount(FountainDialogueGroup group, {FountainDualDialogueSide? side}) {
    final cueColumns = metrics.elementOf(FountainLineType.character, side: side).maxWidthColumns;
    final parentheticalColumns = metrics
        .elementOf(FountainLineType.parenthetical, side: side)
        .maxWidthColumns;
    final dialogueColumns = metrics
        .elementOf(FountainLineType.dialogue, side: side)
        .maxWidthColumns;

    return wrappedLineCount(_characterCueText(group.character), cueColumns) +
        group.children
            .map(
              (child) => switch (child) {
                FountainParenthetical(:final text) => wrappedLineCount(
                  "($text)",
                  parentheticalColumns,
                ),
                _ => wrappedLineCount(
                  child is FountainDialogueLine ? child.text : "",
                  dialogueColumns,
                ),
              },
            )
            .fold(0, (sum, lineCount) => sum + lineCount);
  }

  /// Return the blocks of [document] that are part of the printed screenplay, in source order.
  ///
  /// Sections, synopses, notes and boneyard comments are editor-only constructs: they are never
  /// printed, so the preview skips them entirely.
  static List<FountainBlock> printableBlocks(FountainDocument document) => document.blocks
      .where(
        (block) => switch (block) {
          FountainSection() ||
          FountainSynopsis() ||
          FountainNoteBlock() ||
          FountainBoneyard() => false,
          _ => true,
        },
      )
      .toList(growable: false);

  /// Return how many lines [text] wraps to in a box [maxColumns] characters wide (see
  /// [ocptWrappedLineCount]).
  static int wrappedLineCount(String text, int maxColumns) =>
      ocptWrappedLineCount(text, maxColumns);

  /// Get the full character cue line: the name, followed by its parenthetical extension if any.
  static String _characterCueText(FountainCharacter character) =>
      character.extension == null ? character.name : "${character.name} (${character.extension})";

  /// Sum [wrappedLineCount] over [lines] at [maxColumns].
  static int _sumOfWrappedLines(List<String> lines, int maxColumns) =>
      lines.fold(0, (sum, line) => sum + wrappedLineCount(line, maxColumns));

  /// Measure (and caches) the width of one Courier Prime glyph at [fontSize] logical pixels.
  ///
  /// A fit to width measures a font size per window width, so the cache is emptied once it holds
  /// [_maxCachedGlyphWidths] sizes rather than growing with every resize.
  static double _measureGlyphWidth(double fontSize) {
    if (_glyphWidthCache.length >= _maxCachedGlyphWidths) {
      _glyphWidthCache.clear();
    }

    return _glyphWidthCache.putIfAbsent(fontSize, () {
      final painter = TextPainter(
        text: TextSpan(
          text: "0",
          style: TextStyle(fontFamily: fontFamily, fontSize: fontSize),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();

      return width;
    });
  }

  /// Measure (and cache) the height of one line of Courier Prime at [fontSize] logical pixels,
  /// with [heightFactor] as its `TextStyle.height`.
  ///
  /// Emptied once it holds [_maxCachedRenderedLineHeights] entries, for the same reason as
  /// [_measureGlyphWidth]'s cache.
  static double _measureRenderedLineHeight(double fontSize, double heightFactor) {
    if (_renderedLineHeightCache.length >= _maxCachedRenderedLineHeights) {
      _renderedLineHeightCache.clear();
    }

    return _renderedLineHeightCache.putIfAbsent((fontSize, heightFactor), () {
      final painter = TextPainter(
        text: TextSpan(
          text: "0",
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: fontSize,
            height: heightFactor,
            letterSpacing: 0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final height = painter.height;
      painter.dispose();

      return height;
    });
  }
}

/// One thing the preview lays out: a single block, or a dual-dialogue pair set side by side.
class OcptEditorPreviewItem extends Equatable {
  /// The index, among the printable blocks, of [block].
  final int blockIndex;

  /// The block of the item, or the left member of a pair.
  final FountainBlock block;

  /// The index, among the printable blocks, of [rightBlock], or null when the item is no pair.
  final int? rightBlockIndex;

  /// The right member of a pair set side by side, or null when the item is a single block.
  final FountainDialogueGroup? rightBlock;

  /// Class constructor
  const OcptEditorPreviewItem({
    required this.blockIndex,
    required this.block,
    this.rightBlockIndex,
    this.rightBlock,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [blockIndex, block, rightBlockIndex, rightBlock];
}
