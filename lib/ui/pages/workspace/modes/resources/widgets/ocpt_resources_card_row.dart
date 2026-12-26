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

  /// Build the cards as a [Flex]: a row, or a column on a phone.
  ///
  /// The tree is the same both ways, only its direction changing, so that a phone turned on its
  /// side keeps what its cards hold: the focus, and what is typed but not yet submitted.
  @override
  Widget build(BuildContext context) {
    final isPhone = ocptIsPhoneWidth(MediaQuery.sizeOf(context).width);

    return Flex(
      direction: isPhone ? Axis.vertical : Axis.horizontal,
      mainAxisSize: isPhone ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: isPhone ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      spacing: _ocptCardGap,
      children: [
        for (final (index, child) in children.indexed)
          Flexible(
            flex: isPhone ? 0 : flexes?[index] ?? 1,
            fit: isPhone ? FlexFit.loose : FlexFit.tight,
            child: child,
          ),
      ],
    );
  }
}
