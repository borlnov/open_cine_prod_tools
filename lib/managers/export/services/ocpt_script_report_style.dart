// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:pdf/pdf.dart';

/// The font size, in points, of the title page's own document name.
const double ocptScriptReportCoverFontSizePt = 24;

/// The font size, in points, of a day's own title and of a shot's heading.
const double ocptScriptReportHeadingFontSizePt = 9;

/// The font size, in points, of a table cell and of a summary item.
const double ocptScriptReportBodyFontSizePt = 8;

/// The font size, in points, of a cell's second line, of the running head and of the legend.
const double ocptScriptReportSmallFontSizePt = 7;

/// The padding, in points, inside one cell of a table.
const double ocptScriptReportCellPaddingPt = 3;

/// The width, in points, of the ring drawn around the number of a circled take.
const double ocptScriptReportRingSizePt = 17;

/// The width of a monospaced glyph, as a fraction of its font size, which is what lets a line be
/// cut to the width of the page by counting its characters.
const double ocptScriptReportGlyphWidthEm = 0.6;

/// The colour every rule and every letter is printed in: the report is read on a photocopy, and
/// nothing in it is carried by a colour.
const PdfColor ocptScriptReportInkColor = PdfColors.black;

/// The width, in points, of the rules of a table.
const double ocptScriptReportRuleWidthPt = 0.4;

/// The fixed width, in points, of the take number column.
const double ocptScriptReportNumberWidthPt = 30;

/// The fixed width, in points, of the day column.
const double ocptScriptReportDayWidthPt = 26;

/// The fixed width, in points, of the clock time column.
const double ocptScriptReportTimeWidthPt = 34;

/// The fixed width, in points, of the length column.
const double ocptScriptReportLengthWidthPt = 36;

/// The fixed width, in points, of the script verdict column.
const double ocptScriptReportScriptWidthPt = 38;
