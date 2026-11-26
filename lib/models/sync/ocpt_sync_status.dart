// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_parked.dart';

/// What `OcptSyncSession` reports of itself, at every moment it runs — the four states the
/// workspace status bar's indicator shows: in sync, syncing, offline with a pending count, or an
/// error.
///
/// This is a status report only: nothing here writes anything, and a mode reads it purely to
/// render — see `OcptSyncSession`'s own doc comment for what actually drives it from one state to
/// the next.
sealed class OcptSyncStatus extends Equatable {
  /// The changesets received and not applied yet: reported by an in-sync and an offline status,
  /// which are the two a run settles on; [OcptSyncParked.none] for the others.
  final OcptSyncParked parked;

  /// Class constructor
  const OcptSyncStatus({this.parked = OcptSyncParked.none});
}

/// Every local edit this replica knows about has been pushed, and every changeset the relay held
/// has been pulled and applied. The steady state, and what a session starts in before its first
/// run.
final class OcptSyncStatusInSync extends OcptSyncStatus {
  /// Class constructor
  const OcptSyncStatusInSync({super.parked});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptSyncStatusInSync(parked: $parked)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [parked];
}

/// A push-then-pull is running right now, whether it was `OcptSyncSession.start`'s own initial
/// run, a `newWorkStream` ping, the periodic push timer, or a `syncNow` call from the status
/// indicator.
final class OcptSyncStatusSyncing extends OcptSyncStatus {
  /// Class constructor
  const OcptSyncStatusSyncing();

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptSyncStatusSyncing()";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => const [];
}

/// The last run could not reach the relay at all — a refused connection, a timeout, a dropped
/// socket — read as a reachability problem rather than the relay itself rejecting the request
/// (that is [OcptSyncStatusError] instead).
///
/// [pendingEditCount] is how many of this replica's own edits are still waiting to be pushed, when
/// that count was cheap enough to compute alongside the failure; null when it wasn't available,
/// which an indicator reads as "at least one, count unknown" rather than "zero".
final class OcptSyncStatusOffline extends OcptSyncStatus {
  /// How many of this replica's own edits are still waiting to be pushed, or null when that count
  /// was not available.
  final int? pendingEditCount;

  /// Class constructor
  const OcptSyncStatusOffline({this.pendingEditCount, super.parked});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptSyncStatusOffline(pendingEditCount: $pendingEditCount, parked: $parked)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [pendingEditCount, parked];
}

/// The relay itself rejected the last run's request — a bad or expired token, a stale cursor,
/// anything `ocpt_sync_relay` reports as an `OcptSyncError` — rather than simply being unreachable
/// (that is [OcptSyncStatusOffline] instead).
final class OcptSyncStatusError extends OcptSyncStatus {
  /// A human-readable detail of what the relay rejected, meant for a log or the status
  /// indicator's panel — never parsed.
  final String message;

  /// Class constructor
  const OcptSyncStatusError(this.message);

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptSyncStatusError(message: $message)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [message];
}
