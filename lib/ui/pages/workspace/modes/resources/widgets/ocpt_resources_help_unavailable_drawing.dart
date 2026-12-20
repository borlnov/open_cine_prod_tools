// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_unavailabilities_card.dart';

/// The drawing of the help page on unavailabilities: the card of a person's sheet with its button.
class OcptResourcesHelpUnavailableDrawing extends StatelessWidget {
  /// Class constructor
  const OcptResourcesHelpUnavailableDrawing({super.key});

  /// Build the card with nothing recorded yet.
  @override
  Widget build(BuildContext context) => OcptPersonSheetUnavailabilitiesCard(
    unavailabilities: const [],
    onUpdated: (
      id, {
      required startDate,
      required endDate,
      required slot,
      required startMinute,
      required endMinute,
      required reason,
      required bases,
    }) {},
    onRemoved: (_) {},
    onAdded: ({
      required startDate,
      required endDate,
      required slot,
      required startMinute,
      required endMinute,
    }) {},
  );
}
