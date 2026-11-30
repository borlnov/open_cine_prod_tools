// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_ticket.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';

/// Hand the object a request asks to bring into view to a mode, once it is loaded, then tell the
/// workspace that the request was taken: the one place every mode but the screenplay honours an
/// `OcptObjectRevealRequest`, on the mode's opening and while it is already on screen.
///
/// The mode builds it below its blocs and says through [isReady] when its data is read; [onReveal]
/// then selects the object. Each request is handed over once. The host then holds an
/// `OcptRevealTicket` for the lists below (`OcptRevealScrollTarget`), which scroll the object into
/// view wherever the mode shows it, and takes it back after [ticketLifetime].
class OcptObjectRevealHost extends StatefulWidget {
  /// How long the ticket stays available to the lists, which may be built a little after the
  /// object was selected (a view or a tab opened by the selection).
  static const Duration ticketLifetime = Duration(seconds: 3);

  /// The request the workspace holds for this mode, or null.
  final OcptObjectRevealRequest? request;

  /// Whether the mode has read its data, from which point it can select an object.
  final bool isReady;

  /// Called with the object to select.
  final ValueChanged<OcptConflictGoToRequest> onReveal;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptObjectRevealHost({
    super.key,
    required this.request,
    required this.isReady,
    required this.onReveal,
    required this.child,
  });

  /// Create the [_OcptObjectRevealHostState] remembering the request handed over.
  @override
  State<OcptObjectRevealHost> createState() => _OcptObjectRevealHostState();
}

/// The state of [OcptObjectRevealHost].
class _OcptObjectRevealHostState extends State<OcptObjectRevealHost> {
  /// The request already handed over, so that a rebuild does not hand it over twice.
  OcptObjectRevealRequest? _handed;

  /// The ticket the lists below read.
  final ValueNotifier<OcptRevealTicket?> _ticket = ValueNotifier(null);

  /// The timer taking the ticket back.
  Timer? _expiry;

  /// Hand the request over, when the mode is ready.
  @override
  void initState() {
    super.initState();
    _handOver();
  }

  /// Hand the request over, when it changed or the mode became ready.
  @override
  void didUpdateWidget(OcptObjectRevealHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _handOver();
  }

  /// Build [OcptObjectRevealHost.child].
  @override
  Widget build(BuildContext context) => OcptRevealScope(ticket: _ticket, child: widget.child);

  /// Hand [OcptObjectRevealHost.request] to the mode after the frame, and consume it.
  void _handOver() {
    final request = widget.request;
    if (request == null) {
      _handed = null;

      return;
    }

    if (!widget.isReady || identical(request, _handed)) {
      return;
    }

    _handed = request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      widget.onReveal(request.request);
      _publish(OcptRevealTicket(request: request.request));
      try {
        context.read<OcptWorkspaceBloc>().add(const OcptWorkspaceRevealRequestConsumedEvent());
      } on ProviderNotFoundException {
        // A mode mounted alone has no workspace to tell.
      }
    });
  }

  /// Hand [ticket] to the lists below, and take it back after the ticket's lifetime.
  void _publish(OcptRevealTicket ticket) {
    _expiry?.cancel();
    _ticket.value = ticket;
    _expiry = Timer(OcptObjectRevealHost.ticketLifetime, () {
      if (identical(_ticket.value, ticket)) {
        _ticket.value = null;
      }
    });
  }

  /// Release the ticket and its timer.
  @override
  void dispose() {
    _expiry?.cancel();
    _ticket.dispose();
    super.dispose();
  }
}
