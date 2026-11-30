// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';

/// The registry of what holds an edit its person has typed and the project does not hold yet (a
/// field in its debounce), which a sync flushes before it applies a changeset of another replica.
///
/// Written after the changeset, such an edit would be stamped as knowing what the peer wrote, and
/// would replace the peer's text without a word. Written before it, the edit has its own stamp
/// and the two writes meet as a conflict. The registry knows nothing of the widgets or the modes
/// that register: it holds callbacks, which the open project's modes hand it.
class OcptPendingEditsRegistry {
  /// The longest a flush is waited for, so that a field that never answers cannot hold a sync.
  static const flushTimeout = Duration(seconds: 3);

  /// The flushers registered, in registration order.
  final List<Future<void> Function()> _flushers = [];

  /// Tell whether any flusher is registered.
  bool get hasFlushers => _flushers.isNotEmpty;

  /// Register [flusher], which writes what a mode holds unsaved and throws when it could not, and
  /// answer what unregisters it.
  VoidCallback register(Future<void> Function() flusher) {
    _flushers.add(flusher);

    return () => _flushers.remove(flusher);
  }

  /// Await every registered flusher, one after the other, each for [flushTimeout] at most.
  ///
  /// Never throws: a flusher that failed or took too long lets the apply go on, and its edit stays
  /// pending in its field (so it is written later, and meets the peer's write then). Nothing runs
  /// when nothing is registered.
  Future<void> flushAll() async {
    for (final flusher in List.of(_flushers)) {
      try {
        await flusher().timeout(flushTimeout);
      } catch (error) {
        buildOcptLogsHelper('pending_edits_registry')
            .w('A pending edit could not be written before a changeset was applied: $error');
      }
    }
  }
}
