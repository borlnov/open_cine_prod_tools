// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:sqlite3/sqlite3.dart';

/// Leave the changesets waiting parked out of a staged copy of a project, whose payloads may hold
/// what an erasure took out.
abstract final class OcptProjectPackageParkedOps {
  /// Drop the parked changesets of [staged], which must hold their table.
  ///
  /// A copy of the project joined by a device reads each relay from its cursor: the cursor is first
  /// brought back behind what was parked, or what is dropped here would never reach that device.
  static void drop(Database staged) {
    final hasCursors = staged.select(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'sync_relay_cursors'",
    );
    if (hasCursors.isNotEmpty) {
      staged.execute(
        "UPDATE sync_relay_cursors SET last_applied_sequence = MIN(last_applied_sequence, "
        "(SELECT MIN(sequence) - 1 FROM sync_parked_changesets p "
        "WHERE p.relay_id = sync_relay_cursors.relay_id)) "
        "WHERE relay_id IN (SELECT relay_id FROM sync_parked_changesets)",
      );
    }
    staged.execute("DELETE FROM sync_parked_changesets");
  }
}
