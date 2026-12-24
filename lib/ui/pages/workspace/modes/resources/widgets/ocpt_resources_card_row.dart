// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';

/// The space between two cards of a sheet, in logical pixels.
const double _ocptCardGap = 12;

/// The cards of one line of a resources sheet: side by side, or one under the other on a phone,
/// which has no room to set two of them side by side.
class OcptResourcesCardRow extends StatelessWidget {
  /// The cards, from left to right.
  final List<Widget> children;

  /// The share of the line each card takes, one per child, or null for equal shares. A phone
  /// ignores it.
  final List<int>? flexes;

  /// Class constructor
  const OcptResourcesCardRow({super.key, required this.children, this.flexes});

  /// Build the cards as a [Row], or as a [Column] on a phone.
  @override
  Widget build(BuildContext context) {
    if (ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _ocptCardGap,
        children: children,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _ocptCardGap,
      children: [
        for (final (index, child) in children.indexed)
          Expanded(flex: flexes?[index] ?? 1, child: child),
      ],
    );
  }
}
