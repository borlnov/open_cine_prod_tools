// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The chip of the toolbar of the on-set mode: the day followed and the role of the device, which
/// opens the sheet to change either of them.
///
/// The mode and the help of the mode draw the same chip.
class OcptOnSetDayChip extends StatelessWidget {
  /// The number of the day followed.
  final int dayNumber;

  /// The role the mode is shown for.
  final OcptOnSetRole role;

  /// What a long press or a hover says of the chip, or null for nothing.
  final String? tooltip;

  /// Called when the chip is pressed.
  final VoidCallback? onPressed;

  /// Class constructor
  const OcptOnSetDayChip({
    super.key,
    required this.dayNumber,
    required this.role,
    this.tooltip,
    this.onPressed,
  });

  /// Build the chip as a tinted [OcptOnSetControl] holding the day, the role and an arrow.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptOnSetControl(
      look: OcptOnSetControlLook.tinted,
      height: ocptOnSetToolbarChipHeight,
      padding: const EdgeInsets.only(left: 10, right: 4),
      tooltip: tooltip,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              tr.onSetDayChipLabel(
                ocptScheduleDayTagLabel(tr, dayNumber),
                ocptOnSetRoleChipLabel(tr, role),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    );
  }
}
