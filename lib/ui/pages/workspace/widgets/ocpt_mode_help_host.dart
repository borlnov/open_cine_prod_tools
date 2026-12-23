// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_mode_help_cause.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// What opens the help of a mode, wherever the mode is drawn: it is built once the mode has
/// finished loading, tells the `OcptModeHelpBloc` above it whether the help may open by itself,
/// and shows the dialog whenever the bloc asks for it, whether by itself or from the menu.
///
/// It is the only thing that opens the dialog: a mode that has a help provides the bloc, wraps its
/// shell in this host and puts a menu entry sending `OcptModeHelpRequestedEvent`. A mode that has
/// none does none of this, so it shows neither the dialog nor the entry.
///
/// What the open dialog leaves behind (the checkbox, and the mode seen once it is closed, whichever
/// way) is written by a bloc of the dialog's own, which outlives the host: the mode may be rebuilt
/// while the dialog, a route above it, is open.
class OcptModeHelpHost extends StatefulWidget {
  /// Whether nothing stands in the way of the help opening by itself now: no read-only preview, no
  /// sheet open, and on screen what the pages talk about. Read a frame after the host is built, to
  /// decide the opening, and again when the help is about to open by itself, since the mode may
  /// have changed in between.
  final bool canOpenAutomatically;

  /// Make the pages of the help, in the context of the dialog and again when it changes.
  final List<OcptModeHelpPage> Function(BuildContext context) pagesBuilder;

  /// The mode.
  final Widget child;

  /// Class constructor
  const OcptModeHelpHost({
    super.key,
    required this.canOpenAutomatically,
    required this.pagesBuilder,
    required this.child,
  });

  /// Create the state deciding when the opening is evaluated.
  @override
  State<OcptModeHelpHost> createState() => _OcptModeHelpHostState();
}

/// The state of [OcptModeHelpHost]: it evaluates the opening of the mode once the first frame is
/// drawn.
class _OcptModeHelpHostState extends State<OcptModeHelpHost> {
  /// Evaluate the opening of the mode once the first frame of the loaded mode is drawn.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluateOpening());
  }

  /// Build the mode under the listener of the requests.
  @override
  Widget build(BuildContext context) => BlocListener<OcptModeHelpBloc, OcptModeHelpState>(
    listenWhen: (previous, current) => previous.request == null && current.request != null,
    listener: (context, state) {
      context.read<OcptModeHelpBloc>().add(const OcptModeHelpRequestHandledEvent());
      // A help asked for from the menu opens whatever is on screen; one that opens by itself checks
      // again that nothing stands in the way, and is otherwise dropped without the mode being seen.
      if (state.request == OcptModeHelpCause.automatic && !_mayOpenByItself(context)) {
        return;
      }

      unawaited(_show(context, state));
    },
    child: widget.child,
  );

  /// Tell whether nothing stands in the way of the help opening by itself now: the mode allows it
  /// and no other route (a dialog) is over the mode.
  bool _mayOpenByItself(BuildContext context) =>
      widget.canOpenAutomatically && (ModalRoute.of(context)?.isCurrent ?? true);

  /// Tell the bloc whether the help may open by itself.
  void _evaluateOpening() {
    if (!mounted) {
      return;
    }

    context.read<OcptModeHelpBloc>().add(
      OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: _mayOpenByItself(context)),
    );
  }

  /// Show the dialog, then write what its closing leaves behind.
  ///
  /// The bloc doing the writing is made here and not taken from the mode, so that the writes hold
  /// even if the mode is rebuilt, and its own bloc closed, while the dialog is open.
  Future<void> _show(BuildContext context, OcptModeHelpState state) async {
    final dialogBloc = OcptModeHelpDialogBloc(
      mode: context.read<OcptModeHelpBloc>().mode,
      isAutomatic: state.isAutomatic,
    );
    try {
      await OcptModeHelpDialog.show(
        context,
        pagesBuilder: widget.pagesBuilder,
        isAutomatic: state.isAutomatic,
        onAutomaticChanged: (isAutomatic) =>
            dialogBloc.add(OcptModeHelpDialogAutomaticChangedEvent(isAutomatic: isAutomatic)),
      );
    } finally {
      dialogBloc.add(const OcptModeHelpDialogClosedEvent());
      await dialogBloc.stream.firstWhere((dialogState) => dialogState.isSettled);
      await dialogBloc.close();
    }
  }
}
