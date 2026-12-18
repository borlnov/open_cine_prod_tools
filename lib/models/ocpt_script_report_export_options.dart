// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';

/// What the options dialog of the script supervisor's report decides.
class OcptScriptReportExportOptions extends Equatable {
  /// The physical page format to typeset the document with. The pages are always landscape: this
  /// is the paper they are turned on its side.
  final OcptPageFormat format;

  /// {@macro open_cine_prod_tools.exportOptionsPageMargins}
  final FountainPageMargins margins;

  /// The ids of the `OcptShootingDay`s to print, in the order they are printed.
  final List<String> dayIds;

  /// Whether the shots come in shooting order, day by day.
  final bool isShootingOrder;

  /// Whether the shots come in script order, all the printed days together.
  final bool isScriptOrder;

  /// Whether the title page is printed first.
  final bool includeTitlePage;

  /// Class constructor
  const OcptScriptReportExportOptions({
    required this.format,
    required this.margins,
    required this.dayIds,
    required this.isShootingOrder,
    required this.isScriptOrder,
    required this.includeTitlePage,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptScriptReportExportOptions(format: $format, dayIds: $dayIds, "
      "shootingOrder: $isShootingOrder, scriptOrder: $isScriptOrder, "
      "includeTitlePage: $includeTitlePage)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    format,
    margins,
    dayIds,
    isShootingOrder,
    isScriptOrder,
    includeTitlePage,
  ];
}
