// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_conflict_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_status_bar_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// The on-set production mode: following the shoot from the set, one shot at a time.
///
/// It is phone-first: the centre is a single column, with no dock. The toolbar's chip names the
/// day followed and opens the sheet to change it; the bottom bar opens what the day still holds.
class OcptOnSetMode extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? objectRevealRequest;

  /// Create the on-set mode.
  const OcptOnSetMode({super.key, this.objectRevealRequest});

  /// Build the on-set mode as a [MultiBlocProvider].
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => OcptOnSetBloc()),
      // Built with the mode rather than on first read: a view bloc registers itself with the mode
      // bloc when it is built.
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetShotBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
    ],
    child: OcptOnSetConflictHost(
      request: objectRevealRequest,
      child: BlocListener<OcptOnSetShotBloc, OcptOnSetShotState>(
        listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
        listener: (context, state) {
          ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
          context.read<OcptOnSetShotBloc>().add(const OcptOnSetShotWriteErrorDismissedEvent());
        },
        child: const _OnSetShell(),
      ),
    ),
  );
}

/// The shell of [OcptOnSetMode], separated from it so [OcptOnSetMode] only wires the blocs up.
class _OnSetShell extends StatelessWidget {
  /// Class constructor
  const _OnSetShell();

  /// Build the shell as a [BlocBuilder] over the workspace shell.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetBloc, OcptOnSetState>(
    builder: (context, state) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final tr = Tr.of(context);
      final day = state.selectedDay;
      final modeBloc = context.read<OcptOnSetBloc>();

      return OcptWorkspaceShell(
        title: state.title,
        isDirty: false,
        isReadOnly: state.isReadOnly,
        onBack: () => modeBloc.add(const OcptOnSetBackRequestedEvent()),
        modeLabel: tr.workspaceModeLabelOnSet,
        toolbarActions: [
          if (day != null)
            Tooltip(
              message: tr.onSetDayChipTooltip,
              child: TextButton.icon(
                onPressed: () =>
                    modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.day)),
                icon: const Icon(Icons.arrow_drop_down),
                iconAlignment: IconAlignment.end,
                label: Text(ocptScheduleDayTagLabel(tr, day.dayNumber)),
              ),
            ),
        ],
        centre: const OcptOnSetView(),
        statusBar: OcptOnSetStatusBarView(state: state),
      );
    },
  );
}
