// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_horizontal_scroll_view.dart';

/// The header and the rows of a table of the sharing page, which scroll sideways together where
/// the card is narrower than their fixed columns leave room for a name.
class OcptBudgetSharingTable extends StatelessWidget {
  /// The width under which the table scrolls rather than squeezing its columns, in logical pixels.
  final double minWidth;

  /// The header and the rows, from the top.
  final List<Widget> children;

  /// Class constructor
  const OcptBudgetSharingTable({super.key, required this.minWidth, required this.children});

  /// Build the table as an [OcptHorizontalScrollView] at least [minWidth] wide.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => OcptHorizontalScrollView(
      showsBar: constraints.maxWidth < minWidth,
      child: SizedBox(
        width: math.max(constraints.maxWidth, minWidth),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    ),
  );
}
