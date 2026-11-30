// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';

/// Make the decisions about conflicts wait for what a mode holds unsaved: while it is mounted, the
/// conflicts bloc awaits [flush] before it writes a decision, so that a pending edit of a field is
/// written first and can never come after the decision and overwrite it.
///
/// [flush] answers false when something could not be written, which stops the decision (the edit
/// stays pending, and the person is told the decision failed). With no conflicts bloc above, it
/// builds [child] and does nothing else.
class OcptConflictFlusherScope extends StatefulWidget {
  /// Write what the mode holds unsaved, and answer whether all of it was written.
  final Future<bool> Function() flush;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptConflictFlusherScope({super.key, required this.flush, required this.child});

  /// Create the [_OcptConflictFlusherScopeState] registering the flusher.
  @override
  State<OcptConflictFlusherScope> createState() => _OcptConflictFlusherScopeState();
}

/// The registry of the widgets below an [OcptConflictFlusherScope] that hold an edit of their own
/// in a debounce (a row with a local copy of its fields): they hand it what hands their edit to
/// the mode, which runs before the mode is flushed.
class _OcptEditHandovers extends InheritedWidget {
  /// The handovers registered so far.
  final Set<FutureOr<void> Function()> handovers;

  /// Class constructor
  const _OcptEditHandovers({required this.handovers, required super.child});

  /// Never tell a dependent: the registry is only ever read at registration.
  @override
  bool updateShouldNotify(_OcptEditHandovers oldWidget) => false;
}

/// Register [handover], which passes on to the mode the edit a widget still holds in a debounce,
/// with the [OcptConflictFlusherScope] above [context], and answer what unregisters it, or null
/// when there is no scope.
///
/// The scope awaits what [handover] answers before it flushes the mode, and the mode's flush waits
/// for the writes the handover started (`AbsOcptViewBloc.writeImmediately`) and reports the one that
/// failed: a handover that raises stops the flush as well.
VoidCallback? ocptRegisterEditHandover(BuildContext context, FutureOr<void> Function() handover) {
  final handovers = context.getInheritedWidgetOfExactType<_OcptEditHandovers>()?.handovers;
  if (handovers == null) {
    return null;
  }

  handovers.add(handover);

  return () => handovers.remove(handover);
}

/// The state of [OcptConflictFlusherScope].
class _OcptConflictFlusherScopeState extends State<OcptConflictFlusherScope> {
  /// The handovers of the widgets that hold an edit of their own.
  final Set<FutureOr<void> Function()> _handovers = {};

  /// Unregister the flusher, or null when none was registered.
  VoidCallback? _unregister;

  /// Register the flusher with the conflicts bloc, when there is one.
  @override
  void initState() {
    super.initState();
    _unregister = ocptMaybeConflictsBloc(context)?.registerFlusher(() async {
      for (final handover in List.of(_handovers)) {
        await handover();
      }
      if (!await widget.flush()) {
        throw StateError('What the mode holds could not be saved before the decision');
      }
    });
  }

  /// Build [OcptConflictFlusherScope.child] under the registry of the handovers.
  @override
  Widget build(BuildContext context) =>
      _OcptEditHandovers(handovers: _handovers, child: widget.child);

  /// Unregister the flusher.
  @override
  void dispose() {
    _unregister?.call();
    super.dispose();
  }
}
