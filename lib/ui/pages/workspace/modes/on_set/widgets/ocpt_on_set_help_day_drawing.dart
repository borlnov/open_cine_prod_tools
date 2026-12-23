// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_size_choice.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The drawing of the fourth page of the help of the on-set mode: the chip of the toolbar naming
/// the day and the role, and under it what it opens: the role followed and the three text sizes.
class OcptOnSetHelpDayDrawing extends StatelessWidget {
  /// The number of the day the chip names.
  final int dayNumber;

  /// The role the chip names.
  final OcptOnSetRole role;

  /// The text size this device chose, the one drawn as the chosen one.
  final OcptOnSetTextSize textSize;

  /// Class constructor
  const OcptOnSetHelpDayDrawing({
    super.key,
    required this.dayNumber,
    required this.role,
    required this.textSize,
  });

  /// Build the chip over the role and the text sizes.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(vertical: metrics.gap * 1.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: metrics.gap * 1.5),
            child: Align(
              alignment: Alignment.centerRight,
              child: OcptOnSetDayChip(dayNumber: dayNumber, role: role, onPressed: () {}),
            ),
          ),
          OcptOnSetListRow(
            isSelected: true,
            title: Text(ocptOnSetRoleLabel(tr, role), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.check),
            onTap: () {},
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: metrics.gap * 1.5),
            child: OcptOnSetTextSizeChoice(textSize: textSize, onSelected: (_) {}),
          ),
        ],
      ),
    );
  }
}
