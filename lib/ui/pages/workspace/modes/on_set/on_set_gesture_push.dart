// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';

/// The push of a gesture of the on-set mode to the other devices of the crew.
///
/// The sync session pushes a local write only once a burst of writes has paused, which suits
/// typing and not a set: when the script supervisor designates the shot or judges a take, the
/// other phones must follow within about a second. A view bloc calls this once such a gesture
/// wrote successfully, and never for a typed text. The sync manager is the one the constructor was
/// given, else the one the global manager registered, else none, which is the case of a test that
/// registers no manager: nothing is pushed then, and a project that is not paired has no session
/// to push for either.
class OcptOnSetGesturePush {
  /// The sync manager handed in, or null to resolve the registered one when a push is called.
  final OcptSyncManager? syncManager;

  /// Class constructor, taking the sync manager a test replaces.
  const OcptOnSetGesturePush({this.syncManager});

  /// Push the local edits of the device now, answering once the push settled.
  ///
  /// The call starts the push before it first waits, so a caller that does not await it still has
  /// it under way.
  Future<void> call() async {
    final manager = resolve();
    if (manager != null) {
      await manager.pushLocalEditsNow();
    }
  }

  /// Get the sync manager to push or to read the sharing through, or null when there is none.
  ///
  /// It is resolved at the push and not at construction, since the manager registered when the
  /// bloc is built may not be the one running when the gesture is made.
  OcptSyncManager? resolve() {
    final handedIn = syncManager;
    if (handedIn != null) {
      return handedIn;
    }

    final managers = AbsGlobalManager.instance?.managers;
    if (managers == null || !managers.isRegistered<OcptSyncManager>()) {
      return null;
    }

    return managers.get<OcptSyncManager>();
  }
}
