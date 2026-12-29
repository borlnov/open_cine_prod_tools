// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:collection';

/// A lane running its calls one at a time, the urgent ones before those that are not, in the
/// order each kind was asked in. A call that is running is never interrupted.
class OcptPriorityLane {
  /// The urgent calls waiting.
  final Queue<Future<void> Function()> _urgent = Queue();

  /// The other calls waiting.
  final Queue<Future<void> Function()> _waiting = Queue();

  /// What completes when nothing runs nor waits any more, or null when nothing does.
  Completer<void>? _busy;

  /// Get what completes once nothing runs nor waits.
  Future<void> get idle => _busy?.future ?? Future.value();

  /// Run [call] when its turn comes, before every call waiting that is not urgent when
  /// [isUrgent], and answer what it answers.
  Future<T> run<T>(Future<T> Function() call, {bool isUrgent = false}) {
    final result = Completer<T>();
    (isUrgent ? _urgent : _waiting).add(() async {
      try {
        result.complete(await call());
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    if (_busy == null) {
      _busy = Completer();
      unawaited(_drain());
    }

    return result.future;
  }

  /// Run the calls waiting until there are none.
  Future<void> _drain() async {
    while (_urgent.isNotEmpty || _waiting.isNotEmpty) {
      await (_urgent.isNotEmpty ? _urgent : _waiting).removeFirst()();
    }
    _busy?.complete();
    _busy = null;
  }
}
