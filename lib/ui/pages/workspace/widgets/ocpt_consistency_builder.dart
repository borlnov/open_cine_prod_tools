// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';

/// Rebuild with the state of the workspace's [OcptConsistencyBloc], or with a state holding no
/// alert when the widget is mounted without one (a test of a single mode's widget): what every
/// tab and section of consistency alerts is built from, so none of them needs the bloc to exist.
class OcptConsistencyBuilder extends StatelessWidget {
  /// Builds the child from the state of the alerts.
  final Widget Function(BuildContext context, OcptConsistencyState state) builder;

  /// Class constructor
  const OcptConsistencyBuilder({super.key, required this.builder});

  /// Build the child, listening to the bloc when there is one.
  @override
  Widget build(BuildContext context) {
    if (ocptMaybeConsistencyBloc(context) == null) {
      return builder(context, const OcptConsistencyState.init());
    }

    return BlocBuilder<OcptConsistencyBloc, OcptConsistencyState>(builder: builder);
  }
}

/// Get the workspace's [OcptConsistencyBloc], or null when there is none above [context].
OcptConsistencyBloc? ocptMaybeConsistencyBloc(BuildContext context) {
  OcptConsistencyBloc? bloc;
  try {
    bloc = context.read<OcptConsistencyBloc>();
  } on ProviderNotFoundException {
    bloc = null;
  }

  return bloc;
}

/// Send [event] to the workspace's [OcptConsistencyBloc] when there is one.
void ocptAddConsistencyEvent(BuildContext context, OcptConsistencyEvent event) =>
    ocptMaybeConsistencyBloc(context)?.add(event);
