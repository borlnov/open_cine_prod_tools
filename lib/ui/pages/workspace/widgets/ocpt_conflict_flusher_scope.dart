// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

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

/// The state of [OcptConflictFlusherScope].
class _OcptConflictFlusherScopeState extends State<OcptConflictFlusherScope> {
  /// Unregister the flusher, or null when none was registered.
  VoidCallback? _unregister;

  /// Register the flusher with the conflicts bloc, when there is one.
  @override
  void initState() {
    super.initState();
    _unregister = ocptMaybeConflictsBloc(context)?.registerFlusher(() async {
      if (!await widget.flush()) {
        throw StateError('What the mode holds could not be saved before the decision');
      }
    });
  }

  /// Unregister the flusher.
  @override
  void dispose() {
    _unregister?.call();
    super.dispose();
  }

  /// Build [OcptConflictFlusherScope.child].
  @override
  Widget build(BuildContext context) => widget.child;
}
