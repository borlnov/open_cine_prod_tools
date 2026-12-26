// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';

/// The [OcptSheetCloser] of the sheet a widget is drawn in.
class OcptSheetScope extends InheritedWidget {
  /// The closer of the sheet.
  final OcptSheetCloser closer;

  /// Class constructor
  const OcptSheetScope({super.key, required this.closer, required super.child});

  /// Tell whether the closer changed.
  @override
  bool updateShouldNotify(OcptSheetScope oldWidget) => closer != oldWidget.closer;

  /// Get the closer of the sheet [context] is drawn in, or null when it is in none.
  static OcptSheetCloser? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OcptSheetScope>()?.closer;
}
