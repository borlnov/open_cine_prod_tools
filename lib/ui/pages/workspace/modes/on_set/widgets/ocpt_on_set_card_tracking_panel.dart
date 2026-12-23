// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_tracking_sheet.dart';

/// The panel of the option tracking the offload of the cards, opened from the day sheet: it reads
/// the option from the mode's state and writes it through the cards bloc. Closing it comes back to
/// the day sheet.
class OcptOnSetCardTrackingPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetCardTrackingPanel({super.key, required this.state});

  /// Build the sheet of the option.
  @override
  Widget build(BuildContext context) => OcptOnSetCardTrackingSheet(
    isTracking: state.tracksMediaOffload,
    onChanged: state.isReadOnly
        ? null
        : (tracks) => context.read<OcptOnSetCardsBloc>().add(
            OcptOnSetCardsTrackingSetEvent(tracks: tracks),
          ),
    onClosed: () => context.read<OcptOnSetBloc>().add(
      const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.day),
    ),
  );
}
