// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/src/ocpt_relay_store.dart';
import 'package:ocpt_sync_relay/src/ocpt_relay_upstream_client.dart';

/// What [OcptRelayReconciler.reconcileProject] moved in one run.
///
/// The changeset counts are what each side lacked of the other's log. The blob figures are the
/// same for blobs: what was copied each way, what a side refused (past a cap or a quota), and
/// whether the upstream knows blobs at all — an older upstream does not, and the run then skips
/// blobs and says so in [blobsSupported], leaving the changeset reconciliation untouched. The
/// deletion figures count the blob deletions each side learnt from the other.
class OcptRelayReconcileResult {
  /// How many changesets were genuinely new to the upstream.
  final int pushed;

  /// How many changesets were genuinely new to this relay.
  final int pulled;

  /// How many blobs were copied to the upstream.
  final int blobsPushed;

  /// How many blobs were copied from the upstream.
  final int blobsPulled;

  /// How many blobs a side refused (over its per-blob cap, or past the project's quota), in either
  /// direction: they stay missing on that side and are tried again by the next run.
  final int blobsRefused;

  /// Whether the upstream knows the blob routes; false when it is an older relay, whose blobs were
  /// then skipped.
  final bool blobsSupported;

  /// How many blob deletions the upstream did not know and was given.
  final int deletionsPushed;

  /// How many blob deletions this relay did not know and applied.
  final int deletionsPulled;

  /// Whether the upstream can delete blobs; false when it is an older relay, which then keeps what
  /// was deleted here and hands it back.
  final bool deletionsSupported;

  /// Create a result of the given counts.
  const OcptRelayReconcileResult({
    required this.pushed,
    required this.pulled,
    this.blobsPushed = 0,
    this.blobsPulled = 0,
    this.blobsRefused = 0,
    this.blobsSupported = true,
    this.deletionsPushed = 0,
    this.deletionsPulled = 0,
    this.deletionsSupported = true,
  });
}

/// Reconcile one project's changeset log and blobs between a local [OcptRelayStore] (a set
/// relay's own,
/// gathered offline over a shoot) and an upstream relay reached through [upstream] (typically the
/// production's prep relay) — the whole of the set relay's evening reconciliation.
///
/// [reconcileProject] pushes what the local store holds that the upstream does not, then pulls
/// what the upstream holds that the local store does not — both directions deduped by
/// [OcptChangesetEnvelope.changesetId] ([OcptRelayStore.append] is idempotent on it, and so is the
/// upstream's own `append` route, per `OcptRelayServer`'s own doc comment). No domain merge
/// happens here: this class only replicates opaque changeset logs between two relays, exactly as
/// either relay replicates with any of its own replicas — the app's existing per-column merge is
/// what makes the two crews' edits converge, once each side has read the other's log.
///
/// Blob deletions follow the changesets: the two sides end up with the union of the deletions they
/// recorded, by deletion id, each applying the ones it did not know. A deletion already known is
/// never applied again, so a blob put back after it stays. An upstream that cannot delete is
/// skipped for deletions only and reported.
///
/// Both relays keep serving while a run goes on, so a delete may be asked at any point of it. No
/// copy lands on a side that was asked to delete that blob since the run looked, and the blob is
/// then deleted on the side it was to come from. That holds even for a delete that added no record
/// ([OcptRelayStore.deleteBlob]), which no later run would carry.
///
/// Blobs come last: each side lists the blob ids it holds, and the ones the other lacks
/// are copied across (get, then put), the bytes re-hashed on the way in so a corrupt copy is never
/// stored under an id that is not its digest. An upstream that does not know the blob routes is
/// skipped for blobs and reported, never failing the changesets.
///
/// Snapshots and history marks are never exchanged: the state a set relay's morning snapshot
/// covers is what the prep relay already held when the project was handed to it, and a mark says
/// something of one relay's log only. The changeset a device seeds the set relay with travels
/// upstream with the day's, and applying it changes nothing there.
///
/// A changeset whose content was replaced on one side keeps its `changesetId`, so neither version
/// of it travels to the other side: each relay is cleaned by the replicas that connect to it.
///
/// Re-running [reconcileProject] for the same project is always safe. In the common case, the
/// per-upstream cursors [OcptRelayStore.reconcileCursors] tracks mean a re-run pushes and pulls
/// nothing new. Even when a cursor is stale or absent — a fresh set relay, a store restored from
/// a backup — the `changesetId` dedup on both ends is the real safety net: a changeset already
/// known to either side is a no-op to re-send, so reconciling twice, or against a cursor reset to
/// zero, converges to the same state as reconciling once.
class OcptRelayReconciler {
  /// This relay's own storage — where a push reads from and a pull writes to.
  final OcptRelayStore store;

  /// The upstream relay this reconciler pushes to and pulls from.
  final OcptRelayUpstreamClient upstream;

  /// Create a reconciler moving changesets between [store] (this relay's own) and [upstream].
  const OcptRelayReconciler({required this.store, required this.upstream});

  /// Reconcile [projectId]'s changeset log with [upstream]: first push, then pull, then save the
  /// cursors this run advanced. [enrolmentSecret] is forwarded to every push
  /// (`OcptRelayUpstreamClient.appendChangeset`) so the upstream can create [projectId] on its own
  /// side the first time this project is ever pushed to it; pass null once it is known to already
  /// exist there.
  ///
  /// Returns how many changesets were genuinely new on each side this run — both zero on a re-run
  /// with nothing new on either side. "Genuinely new" matters because a push and a pull in the
  /// same run see each other's own work as an echo, and neither is counted twice nor mistaken for
  /// new content:
  ///
  /// - `pushed` is exactly what was read off [store]'s own log after the push cursor and sent
  ///   upstream — never inflated by the pull step, since the pull step never writes to [upstream].
  /// - `pulled` excludes any changeset [store] already held *before this call started* — in
  ///   particular, the very changesets just pushed above, which `readChangesetsSince` on
  ///   [upstream] hands back again the moment they land in its own log, are recognised by their
  ///   `changesetId` and not counted as newly pulled, even though [OcptRelayStore.append] still
  ///   runs on them (a no-op, since they are already there).
  /// - The push cursor ends on the last position up to which everything [store] holds is known to
  ///   [upstream], pushed by this run or read back from it. So it also passes what the pull step
  ///   added, which a later run has no need to send back. It stops short of a changeset appended to
  ///   [store] while this run was pushing, which the next run pushes, together with what was pulled
  ///   after it: sending those again changes nothing
  ///   ([OcptRelayUpstreamClient.appendChangeset] is idempotent on `changesetId`), though that run
  ///   counts them in `pushed`.
  Future<OcptRelayReconcileResult> reconcileProject({
    required String projectId,
    String? enrolmentSecret,
  }) async {
    // Taken before anything moves: what either side is asked to delete from here on is asked
    // while this run goes on.
    final startMark = store.deletionMark(projectId);
    final remoteDeletions = await upstream.listBlobDeletions(projectId);
    final upstreamKey = upstream.baseUri.toString();
    final cursors = store.reconcileCursors(upstream: upstreamKey, projectId: projectId);

    // Snapshot of what this store already knows, taken before either half of this run mutates
    // anything, so the pull step below can tell a genuinely new changeset apart from an echo of
    // what this run itself just pushed (see this method's own doc comment).
    final alreadyKnownIds = store
        .readSince(projectId, OcptSequenceNumber.zero)
        .map((changeset) => changeset.envelope.changesetId)
        .toSet();

    final toPush = store.readSince(projectId, cursors.push);
    for (final changeset in toPush) {
      await upstream.appendChangeset(
        projectId,
        changeset.envelope,
        enrolmentSecret: enrolmentSecret,
      );
    }

    var pullCursor = cursors.pull;
    var pulled = 0;
    final toPull = await upstream.readChangesetsSince(projectId, pullCursor);
    for (final changeset in toPull) {
      store.append(projectId, changeset.envelope);
      if (!alreadyKnownIds.contains(changeset.envelope.changesetId)) {
        pulled += 1;
      }
      if (changeset.sequenceNumber > pullCursor) {
        pullCursor = changeset.sequenceNumber;
      }
    }

    // Never past a changeset the upstream does not have: one may have been appended here since the
    // ones to push were read.
    final knownUpstream = {
      for (final changeset in [...toPush, ...toPull]) changeset.envelope.changesetId,
    };
    var pushCursor = cursors.push;
    for (final changeset in store.readSince(projectId, cursors.push)) {
      if (!knownUpstream.contains(changeset.envelope.changesetId)) {
        break;
      }
      pushCursor = changeset.sequenceNumber;
    }

    store.saveReconcileCursors(
      upstream: upstreamKey,
      projectId: projectId,
      push: pushCursor,
      pull: pullCursor,
    );

    // Before the blobs, or what one side deleted would be copied back from the other.
    final deletions = await _reconcileDeletions(
      projectId,
      remote: remoteDeletions,
      startMark: startMark,
    );
    final blobs = await _reconcileBlobs(
      projectId,
      deletedHere: deletions.deletedHere,
      localMark: deletions.localMark,
      deletedThere: deletions.deletedThere,
      upstreamMark: deletions.upstreamMark,
    );

    return OcptRelayReconcileResult(
      pushed: toPush.length,
      pulled: pulled,
      blobsPushed: blobs.pushed,
      blobsPulled: blobs.pulled,
      blobsRefused: blobs.refused,
      blobsSupported: blobs.supported,
      deletionsPushed: deletions.pushed,
      deletionsPulled: deletions.pulled,
      deletionsSupported: deletions.supported,
    );
  }

  /// Give [upstream] the blob deletions of [projectId] it does not know, and apply to [store] the
  /// ones it does not know, [remote] being what the upstream listed and [startMark] this store's
  /// mark when the run started.
  ///
  /// Also answer what the blob copies that follow must respect on each side, so that they do not
  /// undo a delete asked while this run goes on: the blobs already deleted there since the run
  /// looked, and the mark ([OcptRelayStore.deletionMark]) a copy is conditional on. The upstream's
  /// mark is null when it cannot delete.
  Future<
    ({
      int pushed,
      int pulled,
      bool supported,
      Set<String> deletedHere,
      int localMark,
      Set<String> deletedThere,
      int? upstreamMark,
    })
  >
  _reconcileDeletions(
    String projectId, {
    required ({OcptRelayBlobStatus status, int mark, List<OcptBlobDeletion> deletions}) remote,
    required int startMark,
  }) async {
    final unsupported = (
      pushed: 0,
      pulled: 0,
      supported: false,
      deletedHere: const <String>{},
      localMark: startMark,
      deletedThere: const <String>{},
      upstreamMark: null,
    );

    if (remote.status == OcptRelayBlobStatus.unsupported) {
      return unsupported;
    }

    final remoteIds = {for (final deletion in remote.deletions) deletion.deletionId};
    final toPush = [
      for (final deletion in store.listBlobDeletions(projectId))
        if (!remoteIds.contains(deletion.deletionId)) deletion,
    ];
    final sent = await upstream.applyBlobDeletions(projectId, toPush, since: remote.mark);
    if (sent.status == OcptRelayBlobStatus.unsupported) {
      return unsupported;
    }

    // No await from here, so that the mark taken after applying hides no delete asked meanwhile.
    final deletedHere = store.blobIdsDeletedAfter(projectId, startMark);
    var pulled = 0;
    for (final deletion in remote.deletions) {
      if (store.applyBlobDeletion(projectId, deletion)) {
        pulled += 1;
      }
    }

    return (
      pushed: toPush.length,
      pulled: pulled,
      supported: true,
      deletedHere: deletedHere,
      localMark: store.deletionMark(projectId),
      deletedThere: sent.deletedSince,
      upstreamMark: sent.mark,
    );
  }

  /// Copy to [upstream] the blobs of [projectId] it lacks, and from it the ones [store] lacks.
  /// What the receiving side was asked to delete since this run looked is not copied but deleted
  /// on the other side too (see [_reconcileDeletions] for the four last parameters).
  Future<({int pushed, int pulled, int refused, bool supported})> _reconcileBlobs(
    String projectId, {
    required Set<String> deletedHere,
    required int localMark,
    required Set<String> deletedThere,
    required int? upstreamMark,
  }) async {
    final remote = await upstream.listBlobs(projectId);
    if (remote.status == OcptRelayBlobStatus.unsupported) {
      return (pushed: 0, pulled: 0, refused: 0, supported: false);
    }

    final remoteIds = remote.blobIds.toSet();
    final localIds = store.listBlobIds(projectId).toSet();
    var pushed = 0;
    var pulled = 0;
    var refused = 0;

    for (final blobId in localIds.difference(remoteIds)) {
      if (deletedThere.contains(blobId)) {
        store.deleteBlob(projectId, blobId);
        continue;
      }
      final bytes = store.getBlob(projectId, blobId);
      if (bytes == null) {
        continue;
      }
      final status = await upstream.putBlob(
        projectId,
        blobId,
        bytes,
        unlessDeletedAfter: upstreamMark,
      );
      switch (status) {
        case OcptRelayBlobStatus.ok:
          pushed += 1;
        case OcptRelayBlobStatus.unsupported:
          return (pushed: pushed, pulled: pulled, refused: refused, supported: false);
        case OcptRelayBlobStatus.payloadTooLarge:
        case OcptRelayBlobStatus.quotaExceeded:
        case OcptRelayBlobStatus.unknownBlob:
          refused += 1;
        case OcptRelayBlobStatus.deletedMeanwhile:
          store.deleteBlob(projectId, blobId);
      }
    }

    for (final blobId in remoteIds.difference(localIds)) {
      // Put back since, it is wanted again: what was deleted no longer says anything.
      if (deletedHere.contains(blobId) && !store.hasBlob(projectId, blobId)) {
        await upstream.deleteBlob(projectId, blobId);
        continue;
      }
      final fetched = await upstream.getBlob(projectId, blobId);
      final bytes = fetched.bytes;
      if (fetched.status == OcptRelayBlobStatus.unsupported) {
        return (pushed: pushed, pulled: pulled, refused: refused, supported: false);
      }
      if (bytes == null || !_hashesTo(bytes, blobId)) {
        // Listed and gone by the time it was asked for, or not the bytes its id says: not copied.
        continue;
      }
      switch (store.putBlob(projectId, blobId, bytes, unlessDeletedAfter: localMark)) {
        case OcptRelayBlobPutOutcome.stored:
          pulled += 1;
        case OcptRelayBlobPutOutcome.alreadyHeld:
          break;
        case OcptRelayBlobPutOutcome.deletedMeanwhile:
          await upstream.deleteBlob(projectId, blobId);
        case OcptRelayBlobPutOutcome.tooLarge:
        case OcptRelayBlobPutOutcome.quotaExceeded:
          refused += 1;
      }
    }

    return (pushed: pushed, pulled: pulled, refused: refused, supported: true);
  }

  /// Tell whether the SHA-256 of [bytes] is [blobId].
  bool _hashesTo(Uint8List bytes, String blobId) => sha256.convert(bytes).toString() == blobId;
}
