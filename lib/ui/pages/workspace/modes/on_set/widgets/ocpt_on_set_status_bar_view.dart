// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_status_bar.dart';

/// The on-set mode's status bar: how many shots of the day followed are validated.
class OcptOnSetStatusBarView extends StatelessWidget {
  /// The mode's state, which the counters are read from.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetStatusBarView({super.key, required this.state});

  /// Build the status bar view as an [OcptWorkspaceStatusBar].
  @override
  Widget build(BuildContext context) => OcptWorkspaceStatusBar(
    counters: [
      if (state.selectedDayId != null)
        Tr.of(context).onSetStatusBarShots(state.validatedShotCount, state.dayShots.length),
    ],
    nonDroppableCount: 1,
    trailingText: "",
    trailing: const SizedBox.shrink(),
  );
}
