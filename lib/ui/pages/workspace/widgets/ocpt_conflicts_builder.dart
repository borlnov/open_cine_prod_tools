// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';

/// Rebuild with the state of the workspace's [OcptConflictsBloc], or with a state holding no
/// conflict when the widget is mounted without one (a test of a single mode's widget): what every
/// signal and panel about the conflicts is built from, so none of them needs the bloc to exist.
class OcptConflictsBuilder extends StatelessWidget {
  /// Builds the child from the state of the conflicts.
  final Widget Function(BuildContext context, OcptConflictsState state) builder;

  /// Class constructor
  const OcptConflictsBuilder({super.key, required this.builder});

  /// Build the child, listening to the bloc when there is one.
  @override
  Widget build(BuildContext context) {
    if (ocptMaybeConflictsBloc(context) == null) {
      return builder(context, const OcptConflictsState.init());
    }

    return BlocBuilder<OcptConflictsBloc, OcptConflictsState>(builder: builder);
  }
}

/// Get the workspace's [OcptConflictsBloc], or null when there is none above [context].
OcptConflictsBloc? ocptMaybeConflictsBloc(BuildContext context) {
  OcptConflictsBloc? bloc;
  try {
    bloc = context.read<OcptConflictsBloc>();
  } on ProviderNotFoundException {
    bloc = null;
  }

  return bloc;
}

/// Send [event] to the workspace's [OcptConflictsBloc] when there is one.
void ocptAddConflictsEvent(BuildContext context, OcptConflictsEvent event) =>
    ocptMaybeConflictsBloc(context)?.add(event);

/// Ask the workspace to switch to [mode], on [episodeId] when it names one, landing on what
/// [revealRequest] names, when there is a workspace above [context].
void ocptRequestMode(
  BuildContext context,
  OcptWorkspaceMode mode, {
  String? episodeId,
  OcptWorkspaceRevealRequest? revealRequest,
}) {
  try {
    context.read<OcptWorkspaceBloc>().add(
      OcptWorkspaceModeSelectedEvent(
        mode: mode,
        episodeId: episodeId,
        revealRequest: revealRequest,
      ),
    );
  } on ProviderNotFoundException {
    // No workspace above: a mode mounted alone has nowhere to switch to.
  }
}

/// Get the id of the episode the workspace above [context] shows, or null when there is none.
String? ocptSelectedEpisodeId(BuildContext context) {
  String? episodeId;
  try {
    episodeId = context.read<OcptWorkspaceBloc>().state.selectedEpisodeId;
  } on ProviderNotFoundException {
    // No workspace above: nothing is on screen.
  }

  return episodeId;
}

/// Call [onRequested] each time the conflicts tab is asked for, for a mode to open it in its dock.
/// Does nothing when there is no [OcptConflictsBloc] above.
class OcptConflictsTabRequestListener extends StatelessWidget {
  /// Called when the tab is asked for.
  final VoidCallback onRequested;

  /// The widget below.
  final Widget child;

  /// Class constructor
  const OcptConflictsTabRequestListener({
    super.key,
    required this.onRequested,
    required this.child,
  });

  /// Build the child, listening to the requests when there is a bloc.
  @override
  Widget build(BuildContext context) {
    if (ocptMaybeConflictsBloc(context) == null) {
      return child;
    }

    return BlocListener<OcptConflictsBloc, OcptConflictsState>(
      listenWhen: (previous, current) => previous.tabRequestEpoch != current.tabRequestEpoch,
      listener: (context, state) => onRequested(),
      child: child,
    );
  }
}
