// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_line_attributions.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_title_page_metrics.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_wysiwyg_codec.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:super_editor/super_editor.dart';

/// The `ParagraphNode` metadata key holding whether the pagination pass decided a node starts a
/// fresh simulated page, read by `OcptFountainEditorStylesheet` to open up extra top padding
/// standing in for the page gap and the previous/next page's margins.
///
/// Its value is **zoom-independent**: the padding in inches of page, minus the one page gap it
/// always carries and the rounding of the lines counted under [ocptPageStartLineTallyMetadataKey]
/// ([ocptPageStartMetadataOf]), so zooming the page never has to write the document (which would
/// be an undo step and would stale the redo stack); the stylesheet turns it back into pixels at the
/// zoom it renders at ([ocptPageStartPaddingOf]). 0 means the node starts no page.
const String ocptStartsNewPageMetadataKey = "ocptStartsNewPage";

/// The `ParagraphNode` metadata key holding, for a node starting a simulated page, how many lines
/// of text lie between the previous page's text origin and this node, by font scale (a
/// `Map<double, int>`, 1 for every body line): the lines whose height the text engine rounds to a
/// whole pixel.
///
/// The rounding is what keeps the padding from scaling with the page: a line asked to be 16.24 px
/// tall renders 16 px tall, a line asked to be 11.68 px renders 12, so the space a page's text
/// really fills is no fixed number of inches. The tally does not depend on the zoom (lines wrap in
/// columns), and with it [ocptPageStartPaddingOf] works out, at the zoom it renders at, the exact
/// padding that lands the node's text on its sheet's top margin, while
/// [ocptStartsNewPageMetadataKey] still stores the same value at every zoom.
const String ocptPageStartLineTallyMetadataKey = "ocptPageStartLineTally";

/// The metadata value of a page start whose padding came out clamped to nothing.
const double _clampedPageStartMetadata = -1;

/// Get the zoom-independent metadata value standing for a page-start [padding] (in logical pixels
/// at [layout]'s zoom) that absorbs the rounding of the lines of [lineTally]: every part of it but
/// the page gap and that rounding scales with the page, so what is stored is the rest, in inches of
/// page.
double ocptPageStartMetadataOf(
  double padding,
  Map<double, int> lineTally,
  OcptEditorPreviewLayout layout,
) {
  if (padding == 0) {
    // A clamped padding (a title page taller than a sheet) still starts a page, and still has to
    // be the same whatever the zoom: it is stored as a value no real padding produces, which reads
    // back as no padding at every zoom (see [ocptPageStartPaddingOf]).
    return _clampedPageStartMetadata;
  }

  final inches =
      (padding - OcptEditorPreviewLayout.pageGap - _roundingOf(lineTally, layout)) /
      layout.pixelsPerInch;
  return inches == 0 ? 1e-9 : inches;
}

/// Get the page-start top padding, in logical pixels at [layout]'s zoom, the [metadata] value
/// stored by [ocptPageStartMetadataOf] stands for, given the [lineTally] stored beside it (0 for a
/// node that starts no page).
double ocptPageStartPaddingOf(Object? metadata, Object? lineTally, OcptEditorPreviewLayout layout) {
  if (metadata is! double || metadata == 0 || metadata == _clampedPageStartMetadata) {
    return 0;
  }

  final rounding = lineTally is Map<double, int> ? _roundingOf(lineTally, layout) : 0.0;
  return math.max(0, metadata * layout.pixelsPerInch + OcptEditorPreviewLayout.pageGap + rounding);
}

/// Get how much less room, in logical pixels at [layout]'s zoom, the lines of [lineTally] really
/// take than their typographic height says: each line at a font scale renders
/// [OcptEditorPreviewLayout.renderedLineHeightAt] tall rather than
/// [OcptEditorPreviewLayout.lineHeight] times that scale. Negative when the engine rounds them up.
double _roundingOf(Map<double, int> lineTally, OcptEditorPreviewLayout layout) =>
    lineTally.entries.fold<double>(
      0,
      (sum, entry) =>
          sum +
          entry.value * (layout.lineHeight * entry.key - layout.renderedLineHeightAt(entry.key)),
    );

/// The result of [computeOcptStyledPagination]: which nodes of a styled editor document start a
/// fresh simulated page (and by how much exact top padding), how many pages the document
/// currently spans, and how much trailing bottom padding fills the last page out to its full
/// height.
class OcptStyledPagination {
  /// The ids of every `ParagraphNode` that starts a page other than the very first one (the
  /// document's first node never carries the flag: there is no page boundary to show above it).
  ///
  /// Always exactly [pageStartTopPaddings]' keys; kept as its own field so callers that only care
  /// about membership (not the exact padding) don't need to go through the map.
  final Set<String> pageStartNodeIds;

  /// For every id in [pageStartNodeIds], the exact top padding (in logical pixels) that node needs
  /// so its text starts precisely at its simulated page's text origin
  /// (`pageIndex * (pageHeight + OcptEditorPreviewLayout.pageGap) + marginTop`), computed by
  /// tracking the estimated Y position content would reach through natural flow alone (the same
  /// per-node line-count estimate [pageStartNodeIds] itself is decided from) and padding by
  /// whatever shortfall remains — rather than a fixed `marginTop + marginBottom + pageGap`
  /// estimate, which only happens to be exact when every earlier page's content exactly fills
  /// [FountainLayoutMetrics.linesPerPage].
  final Map<String, double> pageStartTopPaddings;

  /// For every id in [pageStartNodeIds], how many lines of text, by font scale, lie between the
  /// previous page's text origin and that node: what [ocptPageStartLineTallyMetadataKey] stores,
  /// for its padding to absorb their rounding at any zoom. Empty for a padding clamped to nothing,
  /// whose stored value reads back as no padding whatever the tally.
  final Map<String, Map<double, int>> pageStartLineTallies;

  /// The total number of simulated pages the document currently spans (0 for a document with no
  /// `ParagraphNode`, at least 1 otherwise).
  final int pageCount;

  /// How many leading simulated pages the title page occupies: 1 when the document has one (it
  /// always takes page 1 in full, see below), 0 otherwise.
  ///
  /// This is the offset between a sheet's 0-based index among the painted pages and its 1-based
  /// number among **script** pages, which is the only number `ocptScriptPageNumberLabelOf` — and
  /// therefore the printed screenplay — ever counts in: sheet `i` shows script page
  /// `i - titlePageSheetCount + 1`.
  final int titlePageSheetCount;

  /// The extra padding (in logical pixels) to reserve below the document's last node so its
  /// scrollable content genuinely reaches the bottom edge of the last simulated sheet
  /// (`(pageCount - 1) * (pageHeight + OcptEditorPreviewLayout.pageGap) + pageHeight`), the same
  /// way [pageStartTopPaddings] pads *between* pages: without it, the document's scrollable
  /// content simply ends wherever the last line of text happens to fall, leaving no space to
  /// scroll into so the last sheet's own bottom margin is never shown, only cropped short.
  final double trailingBottomPadding;

  /// Create an [OcptStyledPagination].
  const OcptStyledPagination({
    required this.pageStartNodeIds,
    required this.pageStartTopPaddings,
    required this.pageStartLineTallies,
    required this.pageCount,
    required this.titlePageSheetCount,
    required this.trailingBottomPadding,
  });
}

/// Bucket every `ParagraphNode` of [document] into simulated pages, the same line-estimation
/// approach `OcptEditorPreviewLayout`'s own pagination uses for the raw preview: a running sum of
/// [OcptEditorPreviewLayout.wrappedLineCount] (plus each node's `ocptBlankLinesBefore` metadata,
/// capped like [ocptMaxBlankLinesBeforeSpacing]) is compared against [metrics]'
/// `linesPerPage`, starting a fresh page once it would be exceeded.
///
/// A node classified [FountainLineType.pageBreak] always starts a fresh page itself (rather than
/// being folded into the page it would otherwise fit on): unlike the raw preview, which hides a
/// page break from its printed content and lets the block *after* it open the new page, the
/// styled editor keeps one `ParagraphNode` per source line with no exceptions, so the break line
/// itself is what visually leads the new page.
///
/// [document]'s title-page field nodes (`OcptWysiwygCodec.isTitlePageNode`), if any, are skipped
/// by the per-node flow entirely — they are laid out by `OcptFountainEditorStylesheet`'s own
/// title-page rule, not by this line-estimation pass — but their real rendered height
/// (`computeOcptStyledTitlePageMetrics`'s flow height, the exact geometry that rule itself
/// typesets from) seeds the running Y position before the loop starts, so the padding computed for
/// the first body node accounts for precisely how much of page 1 the title page actually filled,
/// not an idealized full or empty page.
///
/// Independent of that height, a title page's mere presence still always reserves the whole of
/// page 1 for it (matching the PDF exporter's title page, which is likewise always its own page):
/// the first body node is always forced to open page 2, however little of page 1 the title page
/// actually fills in.
///
/// Alongside which nodes start a page, this also tracks an estimated running Y position (in
/// logical pixels) through the document's natural flow, so
/// [OcptStyledPagination.pageStartTopPaddings] and [OcptStyledPagination.trailingBottomPadding]
/// can close the gap between where content happens to land and where each page boundary actually
/// is — see their own doc comments. A line of text advances it by
/// [OcptEditorPreviewLayout.renderedLineHeight], the height the text engine really lays a line out
/// at, and a blank line before a node by [OcptEditorPreviewLayout.lineHeight], the exact padding
/// the stylesheet opens for it: summing the fractional line height for text instead would let each
/// line's rounding error pile up, page after page, until the text drifts off its sheet.
///
/// Pure Dart, independent of any live `SuperEditor` widget, so it can be unit-tested directly
/// against a `MutableDocument` built by `OcptWysiwygCodec.decode`/`decodeWithTitlePage`.
OcptStyledPagination computeOcptStyledPagination({
  required Document document,
  required FountainLayoutMetrics metrics,
  double zoom = 1,
}) {
  final layout = OcptEditorPreviewLayout(metrics: metrics, zoom: zoom);
  final sheetExtent = layout.pageHeight + OcptEditorPreviewLayout.pageGap;

  final hasTitlePage = document.any(
    (node) => node is ParagraphNode && OcptWysiwygCodec.isTitlePageNode(node),
  );

  final pageStartNodeIds = <String>{};
  final pageStartTopPaddings = <String, double>{};
  final pageStartLineTallies = <String, Map<double, int>>{};
  // A title page, when present, always occupies page 1 in full: page 0 is already "spent" before
  // the loop below ever runs, and the body's own flow starts targeting page index 1.
  var pageCount = hasTitlePage ? 1 : 0;
  var pageIndex = hasTitlePage ? 1 : 0;
  var currentLines = 0;
  // The document's own top padding, while page simulation is on, is the first page's true top
  // margin (see `OcptFountainEditorStylesheet.build`), so the flow's starting Y already sits
  // there before the first node's own text. The title page's own content (if any) is laid out by
  // the stylesheet directly and never enters the loop below, but its real rendered height —
  // `computeOcptStyledTitlePageMetrics`'s flow height, the same geometry the stylesheet itself
  // typesets from — is added here so the estimate starts exactly where the title page's own flow
  // actually ends, rather than at `marginTop` as if nothing had been drawn above the body yet
  // (0 when there is no title page, so this collapses to plain `marginTop` in that case).
  //
  // A pathologically long title page (an overlong Contact/Source) could in principle push this
  // past the first body page's own text origin; the padding clamp a few lines below already
  // stops that from going negative, so the worst outcome is the body starting with no extra
  // padding at all rather than pagination throwing.
  final titlePageMetrics = hasTitlePage
      ? computeOcptStyledTitlePageMetrics(document: document, metrics: metrics, zoom: zoom)
      : null;
  var currentY = layout.marginTop + (titlePageMetrics?.flowHeight ?? 0);
  // The lines of text laid out since the last page start that landed on its sheet's text origin,
  // by font scale: the next page start's padding has to absorb their rounding, and stores them so
  // that it can at any zoom. A page start clamped to nothing landed nowhere in particular, so the
  // tally runs on across it.
  final lineTally = <double, int>{...?titlePageMetrics?.lineTally};
  var isFirstBodyNode = true;

  for (final node in document) {
    if (node is! ParagraphNode || OcptWysiwygCodec.isTitlePageNode(node)) {
      continue;
    }

    final type = OcptFountainLineAttributions.typeOfAttributionValue(
      node.getMetadataValue("blockType"),
    );
    final wrappedLines = _wrappedLineCountOf(node, type, metrics);
    final blankLinesBefore = _blankLinesBeforeOf(node);
    final lines = wrappedLines + blankLinesBefore;

    final forcesPageBreak = isFirstBodyNode && hasTitlePage;
    isFirstBodyNode = false;

    if (pageCount == 0) {
      pageCount = 1;
    } else if (forcesPageBreak ||
        type == FountainLineType.pageBreak ||
        currentLines + lines > metrics.linesPerPage) {
      pageCount++;
      // The forced title-page-to-body break targets `pageIndex`, already 1 from initialization,
      // rather than incrementing it again: every other trigger below genuinely advances past a
      // page this same loop already started.
      if (!forcesPageBreak) {
        pageIndex++;
      }
      currentLines = 0;

      // The stylesheet separately opens up `blankLinesBefore * lineHeight` of top padding for
      // this same node (see `OcptFountainEditorStylesheet._blankLinesBeforeTopPadding`), stacked
      // on top of this page-boundary padding: subtracting it here (rather than padding from
      // `currentY` as if this node had no blank lines before it) is what keeps the two paddings'
      // combined total landing the node's text exactly at `desiredY`, instead of one extra
      // `lineHeight` too low.
      final desiredY = pageIndex * sheetExtent + layout.marginTop;
      final blankLinesPadding = blankLinesBefore * layout.lineHeight;
      final padding = (desiredY - currentY - blankLinesPadding).clamp(0.0, double.infinity);
      pageStartNodeIds.add(node.id);
      pageStartTopPaddings[node.id] = padding;
      pageStartLineTallies[node.id] = padding == 0 ? const {} : Map.unmodifiable(lineTally);
      currentY += padding;
      if (padding != 0) {
        lineTally.clear();
      }
    }

    currentLines += lines;
    currentY += wrappedLines * layout.renderedLineHeight + blankLinesBefore * layout.lineHeight;
    if (wrappedLines > 0) {
      lineTally.update(1, (count) => count + wrappedLines, ifAbsent: () => wrappedLines);
    }
  }

  final desiredBottomY = pageCount == 0 ? 0.0 : (pageCount - 1) * sheetExtent + layout.pageHeight;
  final trailingBottomPadding = pageCount == 0
      ? 0.0
      : (desiredBottomY - currentY).clamp(0.0, double.infinity);

  return OcptStyledPagination(
    pageStartNodeIds: pageStartNodeIds,
    pageStartTopPaddings: pageStartTopPaddings,
    pageStartLineTallies: pageStartLineTallies,
    pageCount: pageCount,
    titlePageSheetCount: hasTitlePage ? 1 : 0,
    trailingBottomPadding: trailingBottomPadding,
  );
}

/// Get the number of lines [node] (classified as [type]) is estimated to wrap its own text to, not
/// counting its `ocptBlankLinesBefore` metadata (see [_blankLinesBeforeOf] for that half).
int _wrappedLineCountOf(ParagraphNode node, FountainLineType type, FountainLayoutMetrics metrics) {
  final element = metrics.elementOf(type);
  // A note is drawn as a marker about two characters wide, where its placeholder counts for one.
  final text = node.text.toPlainText().replaceAll(
    AttributedText.placeholderCharacter,
    AttributedText.placeholderCharacter * 2,
  );
  return OcptEditorPreviewLayout.wrappedLineCount(text, element.maxWidthColumns);
}

/// Read [node]'s `ocptBlankLinesBefore` metadata, capped at [ocptMaxBlankLinesBeforeSpacing] to
/// match the extra spacing `OcptFountainEditorStylesheet` actually renders for it.
int _blankLinesBeforeOf(ParagraphNode node) {
  final value = node.getMetadataValue(ocptBlankLinesBeforeMetadataKey);
  final count = value is int ? value : 0;
  return count.clamp(0, ocptMaxBlankLinesBeforeSpacing);
}
