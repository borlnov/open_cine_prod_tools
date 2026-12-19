// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_applied_project_name_ops.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The one path every announcement of applied changes goes through, a sync's and a local
/// decision's alike.
///
/// Changes are handled one at a time, in the order they were added: a rename is read into the open
/// project before the changes carrying it reach any listener, and no later change overtakes it.
class OcptAppliedChangesPipe {
  /// The changes added and not yet handled.
  final StreamController<OcptAppliedChanges> _incoming = StreamController<OcptAppliedChanges>();

  /// The changes handled, which the listeners hear.
  final StreamController<OcptAppliedChanges> _outgoing =
      StreamController<OcptAppliedChanges>.broadcast();

  /// Completed once every change added before [close] has been handled.
  final Completer<void> _drained = Completer<void>();

  /// Get the changes once handled.
  Stream<OcptAppliedChanges> get stream => _outgoing.stream;

  /// Class constructor
  ///
  /// [readNameAgain] reads the name of the open project again from its file; see
  /// [OcptAppliedProjectNameOps.withNameRead].
  OcptAppliedChangesPipe({
    required Future<OcptDatabaseOutcome> Function() readNameAgain,
    required LogsHelper logger,
  }) {
    _incoming.stream
        .asyncMap(
          (changes) => OcptAppliedProjectNameOps.withNameRead(
            changes: changes,
            readNameAgain: readNameAgain,
            logger: logger,
          ),
        )
        .listen(_outgoing.add, onDone: _drained.complete);
  }

  /// Add [changes] to what the listeners are told of, after what was added before. Does nothing
  /// once the pipe is closed.
  void add(OcptAppliedChanges changes) {
    if (!_incoming.isClosed) {
      _incoming.add(changes);
    }
  }

  /// Handle what was added, then close the stream of the listeners.
  Future<void> close() async {
    await _incoming.close();
    await _drained.future;
    await _outgoing.close();
  }
}
