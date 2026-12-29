// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_page.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_confirmation.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_notice_message.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_confirmation.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_empty_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_meter.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_order_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// The workspace: whichever production mode is active fills the window, with the persistent
/// bottom mode switcher underneath it.
///
/// Each mode (the screenplay editor, the breakdown, the shot list, the resources catalogue, the
/// schedule or the budget) builds its own `OcptWorkspaceShell` filling the space above the
/// switcher; the switcher itself lives here, outside every mode's shell, so a mode never has to
/// know about it, let alone thread its active value and selection callback through.
///
/// The `OcptRouterManager` workspace guard guarantees a project is open when this page is reached.
class OcptWorkspacePage extends StatelessWidget {
  /// Create the workspace page.
  const OcptWorkspacePage({super.key});

  /// Build the workspace page as a [BlocProvider].
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => OcptWorkspaceBloc()),
      BlocProvider(create: (context) => OcptConflictsBloc()),
      BlocProvider(create: (context) => OcptConsistencyBloc()),
    ],
    child: const OcptWorkspaceKeyboardMeter(child: _WorkspaceView()),
  );
}

/// The content of [OcptWorkspacePage], separated from it so [OcptWorkspacePage] only wires the
/// [OcptWorkspaceBloc] up.
class _WorkspaceView extends StatelessWidget {
  /// Class constructor
  const _WorkspaceView();

  /// Build the workspace view as a [Scaffold], telling the conflicts notices as they come.
  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<OcptConflictsBloc, OcptConflictsState>(
        listenWhen: (previous, current) =>
            previous.noticeEpoch != current.noticeEpoch && current.notice != null,
        listener: _showConflictsNotice,
      ),
      BlocListener<OcptConflictsBloc, OcptConflictsState>(
        listenWhen: (previous, current) =>
            previous.confirmationEpoch != current.confirmationEpoch && current.confirmation != null,
        listener: ocptConfirmConflictDecision,
      ),
      BlocListener<OcptConsistencyBloc, OcptConsistencyState>(
        listenWhen: (previous, current) =>
            previous.confirmationEpoch != current.confirmationEpoch && current.confirmation != null,
        listener: ocptConfirmConsistencyMerge,
      ),
      BlocListener<OcptConsistencyBloc, OcptConsistencyState>(
        listenWhen: (previous, current) =>
            previous.noticeEpoch != current.noticeEpoch && current.notice != null,
        listener: ocptShowConsistencyNotice,
      ),
    ],
    child: Scaffold(
      body: BlocBuilder<OcptWorkspaceBloc, OcptWorkspaceState>(
        builder: (context, state) {
          if (state.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final bloc = context.read<OcptWorkspaceBloc>();
          // The bar may leave the tree while a sheet it opened is still up.
          final orderContext = context;

          return Column(
            children: [
              Expanded(child: _WorkspaceActiveMode(state: state)),
              // A phone leaves the bar out while the keyboard is up, for want of room.
              if (!(OcptWorkspaceKeyboardScope.isOpenOf(context) &&
                  ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)))
                OcptConflictsBuilder(
                  builder: (context, conflicts) => OcptWorkspaceModeSwitcher(
                    activeMode: state.mode,
                    openConflictCounts: {
                      for (final mode in OcptWorkspaceMode.values)
                        mode: conflicts.openCountOf(mode),
                    },
                    onModeSelected: (mode) => bloc.add(OcptWorkspaceModeSelectedEvent(mode: mode)),
                    phoneModeOrder: state.phoneModeOrder,
                    onPhoneModeOrderRequested: () => unawaited(
                      OcptWorkspaceModeOrderSheet.show(
                        orderContext,
                        order: state.phoneModeOrder,
                        onChanged: (order) =>
                            bloc.add(OcptWorkspacePhoneModeOrderChangedEvent(order: order)),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  /// Tell the person of the notice [state] holds, and mark it told.
  void _showConflictsNotice(BuildContext context, OcptConflictsState state) {
    final notice = state.notice;
    if (notice == null) {
      return;
    }

    final message = ocptConflictsNoticeMessage(
      Tr.of(context),
      state,
      notice,
      Localizations.localeOf(context).toString(),
    );
    ocptShowNotice(context, message, isError: notice.isFailure);
    context.read<OcptConflictsBloc>().add(const OcptConflictsNoticeConsumedEvent());
  }
}

/// The active production mode's own page.
///
/// A mode is handed [OcptWorkspaceState.revealRequest] only when the request is one it knows how
/// to honour; anything else is simply not passed on, so a request meant for another mode never
/// reaches this one. It stays null in the ordinary case, the mode then opening on its own
/// default.
///
/// **Keyed on [OcptWorkspaceState.selectedEpisodeId]** rather than built `const`: switching
/// episode must build a fresh mode bloc that loads from scratch rather than carry over a selected
/// shot, an open tag anchor, a scroll position or a debounced field edit that were scoped to what
/// the mode was showing before — auditing every one of those forever is not a trade this app makes.
/// A remount also reuses, unchanged, the flush-on-leaving-the-tree path each mode already has for
/// the version preview, so a pending write reaches the working copy before the new episode is read.
/// The key is what actually forces it: a `const` widget of the same type short-circuits
/// `Element.update` on identity alone, so without one the mode subtree would simply not rebuild
/// when only [OcptWorkspaceState.selectedEpisodeId] changed — which is also why a mode reads the
/// workspace bloc itself for its episodes rather than being handed them down its own constructor.
/// The cost is stated, not hidden: the mode's own current selection is lost on every switch,
/// including for the schedule and budget modes, which never show the selector themselves but
/// remount all the same when the selection changes under them (entering or leaving a project
/// version preview, say).
class _WorkspaceActiveMode extends StatelessWidget {
  /// The workspace state naming the mode, the episode and the reveal request.
  final OcptWorkspaceState state;

  /// Class constructor
  const _WorkspaceActiveMode({required this.state});

  /// Build the workspace active mode.
  @override
  Widget build(BuildContext context) {
    final key = ValueKey(state.selectedEpisodeId);

    return switch (state.mode) {
      OcptWorkspaceMode.screenplay => OcptEditorPage(
        key: key,
        revealRequest: switch (state.revealRequest) {
          final OcptScreenplayRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.breakdown => OcptBreakdownMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.budget => OcptBudgetMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.production => OcptWorkspaceEmptyMode(
        key: key,
        icon: ocptWorkspaceModeIcon(OcptWorkspaceMode.production),
        message: Tr.of(context).workspaceModeComingSoonTooltip(
          ocptWorkspaceModeLabel(Tr.of(context), OcptWorkspaceMode.production),
        ),
      ),
      OcptWorkspaceMode.schedule => OcptScheduleMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.onSet => OcptOnSetMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.shotList => OcptShotListMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
        revealRequest: switch (state.revealRequest) {
          final OcptShotListRevealRequest request => request,
          _ => null,
        },
      ),
      OcptWorkspaceMode.resources => OcptResourcesMode(
        key: key,
        objectRevealRequest: switch (state.revealRequest) {
          final OcptObjectRevealRequest request => request,
          _ => null,
        },
        revealRequest: switch (state.revealRequest) {
          final OcptResourcesRevealRequest request => request,
          _ => null,
        },
      ),
    };
  }
}
