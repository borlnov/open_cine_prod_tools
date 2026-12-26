// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_horizontal_scroll_view.dart';

/// The header and the rows of a table of the sharing page, which scroll sideways together on a
/// phone, where the card is too narrow for their fixed columns to leave room for a name.
class OcptBudgetSharingTable extends StatelessWidget {
  /// The width under which the table scrolls on a phone rather than squeezing its columns, in
  /// logical pixels.
  final double minWidth;

  /// The header and the rows, from the top.
  final List<Widget> children;

  /// Class constructor
  const OcptBudgetSharingTable({super.key, required this.minWidth, required this.children});

  /// Build the table as an [OcptHorizontalScrollView], at least [minWidth] wide on a phone and as
  /// wide as its card on a wider window.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isNarrow =
          ocptIsPhoneWidth(MediaQuery.sizeOf(context).width) && constraints.maxWidth < minWidth;

      return OcptHorizontalScrollView(
        showsBar: isNarrow,
        child: SizedBox(
          width: isNarrow ? minWidth : constraints.maxWidth,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
    },
  );
}
