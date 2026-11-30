// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

/// Run [handler] of an event whose dialog waits for the answer of its write through [saved], and
/// answer false to it when the handler ended without having answered: a failed write returns
/// before the handler completes it with true.
Future<void> ocptBudgetRunSaving(Completer<bool>? saved, Future<void> Function() handler) async {
  try {
    await handler();
  } finally {
    if (saved != null && !saved.isCompleted) {
      saved.complete(false);
    }
  }
}

/// Dispatch the event [build] makes to [bloc], which completes the `saved` it is given once its
/// write answered, and answer whether that write was ok: what a dialog waits for before it closes.
/// A bloc that is closed answers false at once.
Future<bool> ocptBudgetAwaitWrite<E>(
  Bloc<E, Object?> bloc,
  E Function(Completer<bool> saved) build,
) {
  if (bloc.isClosed) {
    return Future.value(false);
  }

  final saved = Completer<bool>();
  bloc.add(build(saved));

  return saved.future;
}
