// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

/// The default per-blob cap, in bytes: 20 MiB. The one place this default is stated — the server,
/// the store and `buildRelayServerFromEnvironment` all read it from here.
const defaultRelayMaxBlobBytes = 20 * 1024 * 1024;

/// The default per-project blob quota, in bytes: 2 GiB. The one place this default is stated.
const defaultRelayBlobQuotaBytes = 2 * 1024 * 1024 * 1024;

/// The most blob deletions one request may carry.
const maxBlobDeletionsPerRequest = 500;

/// The largest body, in bytes, a request of blob deletions may have.
const maxBlobDeletionsBodyBytes = 128 * 1024;

/// What [OcptRelayStore.putBlob] did with the bytes it was given.
enum OcptRelayBlobPutOutcome {
  /// The blob was not held yet and has now been stored.
  stored,

  /// The project already held this blob: nothing was written, which is a success.
  alreadyHeld,

  /// The blob is larger than the store's per-blob cap and was not stored.
  tooLarge,

  /// Storing the blob would take the project past its quota and it was not stored.
  quotaExceeded,

  /// A delete of the blob was asked after the mark the put was conditional on, and it was not
  /// stored.
  deletedMeanwhile,
}

/// What [OcptRelayStore.replaceChangeset] did with the envelope it was given.
enum OcptRelayChangesetReplaceOutcome {
  /// The content at that sequence number is now the envelope given.
  replaced,

  /// The project's log holds nothing under that sequence number, and nothing was written.
  unknownSequence,

  /// The changeset held under that sequence number has another `changesetId` or another
  /// `originDeviceId`, and nothing was written.
  identityMismatch,

  /// The changeset held under that sequence number holds another content than the one the
  /// replacement was made from, and nothing was written.
  contentMismatch,
}

/// The relay's own storage, over a plain `sqlite3` database file (or an in-memory one, for tests).
///
/// Every table this store owns holds an opaque payload plus routing and bookkeeping columns only:
/// `changesets.payload` is the JSON bytes of an [OcptChangesetEnvelope] and `snapshots.descriptor`/
/// `snapshots.bytes` are, respectively, the JSON of an [OcptSnapshotDescriptor] and the snapshot's
/// own bytes — this class never reads a byte of either, and it declares no table name and no
/// domain type of the app's own. That is the whole point of the relay
/// (`docs/adr/0009-offline-first-sync-through-a-domain-blind-relay.md`): a self-hostable server
/// that cannot see what it is carrying.
///
/// Besides the changeset log ([append]/[readSince]), this store holds each project's latest
/// snapshot ([uploadSnapshot]/[fetchLatestSnapshot]), and only that one. A snapshot never takes
/// anything out of the log: a replica that was away reads the changesets it missed, since only a
/// joining one reads a snapshot.
///
/// The content of one changeset of the log may be replaced ([replaceChangeset]), its position and
/// its identity staying, and each project holds one opaque mark ([historyMark]). The store never
/// learns why either is done. What is superseded or replaced is overwritten in the database file
/// (`secure_delete`), and in its write-ahead log when it has one.
///
/// It also holds each project's opaque blobs ([putBlob]/[getBlob]/[hasBlob]/[listBlobIds]), keyed
/// by the SHA-256 of their bytes. The store never learns what a blob is — a photo, today — only
/// that it is bytes under an id, capped per blob ([maxBlobBytes]) and per project
/// ([blobQuotaBytes]). A blob may be deleted ([deleteBlob]), which overwrites its bytes in the
/// database file and records the deletion ([listBlobDeletions]) so that another relay can apply it
/// too. The store never learns why.
class OcptRelayStore {
  /// The path that opens a private in-memory database instead of a file.
  static const _inMemoryPath = ':memory:';

  /// The largest blob, in bytes, [putBlob] accepts.
  final int maxBlobBytes;

  /// The most bytes of blobs one project may hold; [putBlob] refuses one that would exceed it.
  final int blobQuotaBytes;

  /// The database holding the projects, their changesets, their snapshots, their blobs and the
  /// record of the blobs deleted.
  final Database _db;

  /// Whether a reader kept the write-ahead log from being emptied the last time it was tried.
  bool _isWriteAheadLogPending = false;

  /// Open (creating if absent) the database at [path], and create the schema below if it is not
  /// already there. Pass the literal string `:memory:` to open a private, in-memory database — the
  /// form every test in this package uses.
  ///
  /// [maxBlobBytes] and [blobQuotaBytes] cap a single blob and a project's whole blob holding,
  /// defaulting to [defaultRelayMaxBlobBytes] and [defaultRelayBlobQuotaBytes].
  OcptRelayStore(
    String path, {
    this.maxBlobBytes = defaultRelayMaxBlobBytes,
    this.blobQuotaBytes = defaultRelayBlobQuotaBytes,
  }) : _db = path == _inMemoryPath ? sqlite3.openInMemory() : sqlite3.open(path) {
    // What is deleted is overwritten rather than left in the file's free pages: a deleted blob may
    // be personal data somebody asked to have erased.
    _db.execute('PRAGMA secure_delete = ON');
    try {
      _createSchemaIfAbsent();
      _takeOverOlderDatabase();
      // What an earlier run could not empty out of it.
      _emptyWriteAheadLog();
    } catch (_) {
      _db.dispose();
      rethrow;
    }
  }

  /// Register a new project with [projectId], remembering only [tokenHash] — a fast hash of the
  /// bearer token a caller presents on every later request, never the token itself.
  void createProject({required String projectId, required String tokenHash}) {
    _db.execute('INSERT INTO projects (projectId, tokenHash, createdAt) VALUES (?, ?, ?)', [
      projectId,
      tokenHash,
      DateTime.now().toUtc().toIso8601String(),
    ]);
    _retryEmptyingWriteAheadLog();
  }

  /// Get the project registered under [projectId], or null when none has been created yet.
  ({String projectId, String tokenHash, DateTime createdAt})? findProject(String projectId) {
    final rows = _db.select(
      'SELECT projectId, tokenHash, createdAt FROM projects WHERE projectId = ?',
      [projectId],
    );
    if (rows.isEmpty) {
      return null;
    }

    final row = rows.first;

    return (
      projectId: row['projectId'] as String,
      tokenHash: row['tokenHash'] as String,
      createdAt: DateTime.parse(row['createdAt'] as String),
    );
  }

  /// Append [envelope] to [projectId]'s changeset log, assigning it the next sequence number in
  /// that project's own log — one past the highest sequence number already stored for it, or
  /// [OcptSequenceNumber.zero]'s own `next()` when the log is still empty — and return it.
  ///
  /// Idempotent on [OcptChangesetEnvelope.changesetId]: when [projectId]'s log already holds an
  /// entry for that same `changesetId`, this returns the sequence it was already assigned, without
  /// inserting a second row — the whole point being a set relay that re-pushes a day's log to a
  /// prep relay every evening does not duplicate it on a re-run. Only a first sighting of a
  /// `changesetId` consumes a new sequence number.
  ///
  /// Every `sqlite3` call this method makes runs synchronously on the calling isolate, so within
  /// one relay process this check-then-insert can never race with another append for the same
  /// project — nor can two appends ever race on the same sequence number; nothing further is done
  /// here to serialise concurrent appends across processes.
  OcptSequenceNumber append(String projectId, OcptChangesetEnvelope envelope) {
    final existing = _db.select(
      'SELECT sequence FROM changesets WHERE projectId = ? AND changesetId = ?',
      [projectId, envelope.changesetId],
    );
    if (existing.isNotEmpty) {
      return OcptSequenceNumber(existing.first['sequence'] as int);
    }

    final sequence = _highestSequenceNumber(projectId).next();
    _db.execute(
      'INSERT INTO changesets (projectId, sequence, payload, changesetId) VALUES (?, ?, ?, ?)',
      [projectId, sequence.value, _encodeEnvelope(envelope), envelope.changesetId],
    );
    _retryEmptyingWriteAheadLog();

    return sequence;
  }

  /// Get every changeset appended to [projectId]'s log strictly after [cursor], oldest first — the
  /// same "tail of the log" contract the desktop folder transport's `readSince` keeps, so a
  /// replica behind either one converges the same way.
  List<OcptStoredChangeset> readSince(String projectId, OcptSequenceNumber cursor) {
    final rows = _db.select(
      'SELECT sequence, payload FROM changesets WHERE projectId = ? AND sequence > ? ORDER BY '
      'sequence ASC',
      [projectId, cursor.value],
    );

    return [
      for (final row in rows)
        OcptStoredChangeset(
          sequenceNumber: OcptSequenceNumber(row['sequence'] as int),
          envelope: _decodeEnvelope(row['payload'] as Uint8List),
        ),
    ];
  }

  /// Replace the content of the changeset at [sequence] of [projectId]'s log by [envelope], which
  /// has to carry the `changesetId` and the `originDeviceId` of the changeset held there, and to
  /// have been made from the content held there: [replacedDigest] is its
  /// [OcptChangesetReplacement.digestOf].
  ///
  /// The sequence number and the row stay, so the order of the log does not change, and so does the
  /// creation date of the changeset: whatever `createdAt` [envelope] carries, the held one is kept.
  /// A row written before this store kept `changesetId` in a column of its own is compared with the
  /// envelope stored in it, and gets the column filled, so that [append] recognises the changeset
  /// from then on. The comparison and the write are one transaction.
  OcptRelayChangesetReplaceOutcome replaceChangeset(
    String projectId,
    OcptSequenceNumber sequence,
    OcptChangesetEnvelope envelope, {
    required String replacedDigest,
  }) {
    OcptRelayChangesetReplaceOutcome outcome;
    _db.execute('BEGIN IMMEDIATE');
    try {
      outcome = _replaceChangeset(projectId, sequence, envelope, replacedDigest);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    if (outcome == OcptRelayChangesetReplaceOutcome.replaced) {
      _emptyWriteAheadLog();
    }

    return outcome;
  }

  /// Get the mark [projectId] holds, or null when it holds none.
  String? historyMark(String projectId) {
    final rows = _db.select('SELECT mark FROM history_marks WHERE projectId = ?', [projectId]);

    return rows.isEmpty ? null : rows.first['mark'] as String;
  }

  /// Keep [mark] as [projectId]'s mark, over the one it held; null forgets it.
  void saveHistoryMark(String projectId, String? mark) {
    if (mark == null) {
      _db.execute('DELETE FROM history_marks WHERE projectId = ?', [projectId]);
    } else {
      _db.execute(
        'INSERT INTO history_marks (projectId, mark) VALUES (?, ?) '
        'ON CONFLICT (projectId) DO UPDATE SET mark = excluded.mark',
        [projectId, mark],
      );
    }
    _retryEmptyingWriteAheadLog();
  }

  /// Store [bytes] under [descriptor] as [projectId]'s snapshot, in the place of the one held, and
  /// tell whether it was kept. The changeset log is left as it is.
  ///
  /// The snapshot kept is the one reaching the furthest ([OcptSnapshotDescriptor.sequenceUpTo]),
  /// and the newer one of two reaching as far: one that stops short of the held one is dropped.
  /// The previous one is deleted and the new one written in one transaction, so that the project
  /// is never without a snapshot.
  bool uploadSnapshot(String projectId, OcptSnapshotDescriptor descriptor, Uint8List bytes) {
    final held = _latestSequenceUpTo(projectId);
    if (held != null && descriptor.sequenceUpTo < held) {
      return false;
    }

    _db.execute('BEGIN');
    try {
      _db.execute('DELETE FROM snapshots WHERE projectId = ?', [projectId]);
      _db.execute(
        'INSERT INTO snapshots (projectId, snapshotId, descriptor, bytes, isLatest) '
        'VALUES (?, ?, ?, ?, 1)',
        [projectId, descriptor.snapshotId, _encodeSnapshotDescriptor(descriptor), bytes],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _emptyWriteAheadLog();

    return true;
  }

  /// Get [projectId]'s latest snapshot — its descriptor and its own bytes — or null when it has
  /// none
  /// yet, mirroring `OcptFolderRemoteStorage.fetchLatestSnapshot`.
  (OcptSnapshotDescriptor, Uint8List)? fetchLatestSnapshot(String projectId) {
    final rows = _db.select(
      'SELECT descriptor, bytes FROM snapshots WHERE projectId = ? AND isLatest = 1',
      [projectId],
    );
    if (rows.isEmpty) {
      return null;
    }

    final row = rows.first;
    final descriptor = _decodeSnapshotDescriptor(row['descriptor'] as Uint8List);
    final bytes = row['bytes'] as Uint8List;

    return (descriptor, bytes);
  }

  /// Store [bytes] as [projectId]'s blob [blobId], which the caller has already checked is the
  /// SHA-256 of [bytes] — this store only keys and counts bytes, it never hashes.
  ///
  /// Idempotent: a blob the project already holds is answered
  /// [OcptRelayBlobPutOutcome.alreadyHeld] without writing it again, even when the project is at
  /// its quota. A new blob larger than [maxBlobBytes] is [OcptRelayBlobPutOutcome.tooLarge], and
  /// one that would take the project's total past [blobQuotaBytes] is
  /// [OcptRelayBlobPutOutcome.quotaExceeded]; neither is stored.
  ///
  /// [unlessDeletedAfter] makes the put conditional: with a [deletionMark] taken earlier, a blob
  /// not held whose deletion was asked since is [OcptRelayBlobPutOutcome.deletedMeanwhile]. A copy
  /// made from another relay passes it, since it must not undo a delete asked while it was on its
  /// way.
  OcptRelayBlobPutOutcome putBlob(
    String projectId,
    String blobId,
    Uint8List bytes, {
    int? unlessDeletedAfter,
  }) {
    if (hasBlob(projectId, blobId)) {
      return OcptRelayBlobPutOutcome.alreadyHeld;
    }
    if (unlessDeletedAfter != null &&
        blobIdsDeletedAfter(projectId, unlessDeletedAfter).contains(blobId)) {
      return OcptRelayBlobPutOutcome.deletedMeanwhile;
    }
    if (bytes.length > maxBlobBytes) {
      return OcptRelayBlobPutOutcome.tooLarge;
    }
    if (blobBytesUsed(projectId) + bytes.length > blobQuotaBytes) {
      return OcptRelayBlobPutOutcome.quotaExceeded;
    }

    _db.execute('INSERT INTO blobs (projectId, blobId, bytes) VALUES (?, ?, ?)', [
      projectId,
      blobId,
      bytes,
    ]);
    _retryEmptyingWriteAheadLog();

    return OcptRelayBlobPutOutcome.stored;
  }

  /// Get [projectId]'s blob [blobId], or null when the project does not hold it.
  Uint8List? getBlob(String projectId, String blobId) {
    final rows = _db.select('SELECT bytes FROM blobs WHERE projectId = ? AND blobId = ?', [
      projectId,
      blobId,
    ]);

    return rows.isEmpty ? null : rows.first['bytes'] as Uint8List;
  }

  /// Tell whether [projectId] holds the blob [blobId].
  bool hasBlob(String projectId, String blobId) => _db.select(
    'SELECT 1 FROM blobs WHERE projectId = ? AND blobId = ?',
    [projectId, blobId],
  ).isNotEmpty;

  /// Get the ids of every blob [projectId] holds, in ascending order.
  List<String> listBlobIds(String projectId) {
    final rows = _db.select('SELECT blobId FROM blobs WHERE projectId = ? ORDER BY blobId', [
      projectId,
    ]);

    return [for (final row in rows) row['blobId'] as String];
  }

  /// Delete [projectId]'s blob [blobId], giving its room back to the quota, and record the
  /// deletion under a new id. Tell whether a record was added.
  ///
  /// A blob not held is recorded too, so that another relay which holds it deletes it. None is
  /// added when a deletion of the blob is already on record since it was last stored, so that
  /// asking again adds nothing: that record only takes the newest [deletionMark]. Nothing forbids
  /// putting the same blob again afterwards.
  bool deleteBlob(String projectId, String blobId) {
    if (!hasBlob(projectId, blobId)) {
      // Not held and on record: every way a blob leaves adds a record, so one is newer than the
      // blob's last storing.
      _db.execute('UPDATE blob_deletions SET mark = ? WHERE projectId = ? AND blobId = ?', [
        deletionMark(projectId) + 1,
        projectId,
        blobId,
      ]);
      if (_db.updatedRows > 0) {
        return false;
      }
    }
    _recordDeletion(projectId, OcptBlobDeletion(deletionId: const Uuid().v4(), blobId: blobId));

    return true;
  }

  /// Get the mark of the last delete [projectId] was asked, or zero when it was asked none. Marks
  /// only grow, within this store alone: they are never compared with another relay's.
  int deletionMark(String projectId) {
    final rows = _db.select(
      'SELECT COALESCE(MAX(mark), 0) AS mark FROM blob_deletions WHERE projectId = ?',
      [projectId],
    );

    return rows.first['mark'] as int;
  }

  /// Get the ids of the blobs of [projectId] a delete was asked for after [mark].
  Set<String> blobIdsDeletedAfter(String projectId, int mark) {
    final rows = _db.select('SELECT blobId FROM blob_deletions WHERE projectId = ? AND mark > ?', [
      projectId,
      mark,
    ]);

    return {for (final row in rows) row['blobId'] as String};
  }

  /// Apply [deletion], recorded by another relay: delete the blob it names when [projectId] holds
  /// it, and record it either way. Tell whether it was new: one already recorded is never applied
  /// again, so a blob put back since stays.
  bool applyBlobDeletion(String projectId, OcptBlobDeletion deletion) {
    final known = _db.select(
      'SELECT 1 FROM blob_deletions WHERE projectId = ? AND deletionId = ?',
      [projectId, deletion.deletionId],
    );
    if (known.isNotEmpty) {
      return false;
    }
    _recordDeletion(projectId, deletion);

    return true;
  }

  /// Get every deletion [projectId] has recorded, oldest first.
  List<OcptBlobDeletion> listBlobDeletions(String projectId) {
    final rows = _db.select(
      'SELECT deletionId, blobId FROM blob_deletions WHERE projectId = ? ORDER BY rowid',
      [projectId],
    );

    return [
      for (final row in rows)
        OcptBlobDeletion(deletionId: row['deletionId'] as String, blobId: row['blobId'] as String),
    ];
  }

  /// Get the total size, in bytes, of the blobs [projectId] holds.
  int blobBytesUsed(String projectId) {
    final rows = _db.select(
      'SELECT COALESCE(SUM(LENGTH(bytes)), 0) AS used FROM blobs WHERE projectId = ?',
      [projectId],
    );

    return rows.first['used'] as int;
  }

  /// Get the reconcile cursors this store holds for the upstream relay named by [upstream] and
  /// [projectId], or a pair of [OcptSequenceNumber.zero] when this relay has never reconciled that
  /// project against that upstream yet.
  ///
  /// The two cursors live in different sequence spaces and must never be compared against each
  /// other: `push` is a position in *this* relay's own changeset log (how far [readSince] has
  /// already been drained towards that upstream), while `pull` is a position in *the upstream's*
  /// own log (how far the reconciler has already read from it). They happen to share a row only
  /// because they are both relay-local bookkeeping for the same `(upstream, projectId)` pair — see
  /// `reconcile_cursors`'s own table comment in [_createSchemaIfAbsent].
  ({OcptSequenceNumber push, OcptSequenceNumber pull}) reconcileCursors({
    required String upstream,
    required String projectId,
  }) {
    final rows = _db.select(
      'SELECT pushCursor, pullCursor FROM reconcile_cursors WHERE upstream = ? AND projectId = ?',
      [upstream, projectId],
    );
    if (rows.isEmpty) {
      return (push: OcptSequenceNumber.zero, pull: OcptSequenceNumber.zero);
    }

    final row = rows.first;

    return (
      push: OcptSequenceNumber(row['pushCursor'] as int),
      pull: OcptSequenceNumber(row['pullCursor'] as int),
    );
  }

  /// Persist [push] and [pull] as the reconcile cursors for [upstream]/[projectId] — see
  /// [reconcileCursors] for what each one means. Upserts: a first call for a given
  /// `(upstream, projectId)` pair inserts the row, and every later call overwrites it, so a caller
  /// never has to know in advance whether one already exists.
  void saveReconcileCursors({
    required String upstream,
    required String projectId,
    required OcptSequenceNumber push,
    required OcptSequenceNumber pull,
  }) {
    _db.execute(
      'INSERT INTO reconcile_cursors (upstream, projectId, pushCursor, pullCursor) VALUES (?, ?, '
      '?, ?) '
      'ON CONFLICT (upstream, projectId) DO UPDATE SET pushCursor = excluded.pushCursor, '
      'pullCursor = excluded.pullCursor',
      [upstream, projectId, push.value, pull.value],
    );
    _retryEmptyingWriteAheadLog();
  }

  /// Do the work of [replaceChangeset], inside its transaction.
  OcptRelayChangesetReplaceOutcome _replaceChangeset(
    String projectId,
    OcptSequenceNumber sequence,
    OcptChangesetEnvelope envelope,
    String replacedDigest,
  ) {
    final rows = _db.select('SELECT payload FROM changesets WHERE projectId = ? AND sequence = ?', [
      projectId,
      sequence.value,
    ]);
    if (rows.isEmpty) {
      return OcptRelayChangesetReplaceOutcome.unknownSequence;
    }

    final held = _decodeEnvelope(rows.first['payload'] as Uint8List);
    if (held.changesetId != envelope.changesetId ||
        held.originDeviceId != envelope.originDeviceId) {
      return OcptRelayChangesetReplaceOutcome.identityMismatch;
    }

    if (OcptChangesetReplacement.digestOf(held) != replacedDigest) {
      return OcptRelayChangesetReplaceOutcome.contentMismatch;
    }

    final replacement = OcptChangesetEnvelope(
      changesetId: envelope.changesetId,
      originDeviceId: envelope.originDeviceId,
      lamport: envelope.lamport,
      createdAt: held.createdAt,
      payload: envelope.payload,
      protocolFormat: envelope.protocolFormat,
    );
    _db.execute(
      'UPDATE changesets SET payload = ?, changesetId = ? WHERE projectId = ? AND sequence = ?',
      [_encodeEnvelope(replacement), replacement.changesetId, projectId, sequence.value],
    );
    return OcptRelayChangesetReplaceOutcome.replaced;
  }

  /// Delete the blob [deletion] names, held or not, and record [deletion], in one transaction.
  void _recordDeletion(String projectId, OcptBlobDeletion deletion) {
    _db.execute('BEGIN');
    try {
      _db.execute('DELETE FROM blobs WHERE projectId = ? AND blobId = ?', [
        projectId,
        deletion.blobId,
      ]);
      _db.execute(
        'INSERT INTO blob_deletions (projectId, deletionId, blobId, deletedAt, mark) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          projectId,
          deletion.deletionId,
          deletion.blobId,
          DateTime.now().toUtc().toIso8601String(),
          deletionMark(projectId) + 1,
        ],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _retryEmptyingWriteAheadLog();
  }

  /// Get the position [projectId]'s held snapshot reaches, or null when it has none.
  OcptSequenceNumber? _latestSequenceUpTo(String projectId) {
    final rows = _db.select(
      'SELECT descriptor FROM snapshots WHERE projectId = ? AND isLatest = 1',
      [projectId],
    );

    return rows.isEmpty
        ? null
        : _decodeSnapshotDescriptor(rows.first['descriptor'] as Uint8List).sequenceUpTo;
  }

  /// Bring the database an older relay wrote to what this store expects, in one transaction: a
  /// start cut in the middle leaves it as it was.
  ///
  /// Such a relay holds every snapshot it was ever sent, and only one of each project is kept
  /// ([_dropSupersededSnapshots]). The changesets it left behind its snapshot are moved above it
  /// once ([_renumberStrandedChangesets]) and its push cursors are brought back to zero, the
  /// absence of the `history_marks` table, created here and nowhere else, telling that this is
  /// still to do.
  void _takeOverOlderDatabase() {
    // Nothing is written when there is nothing to do: another process may be using the file.
    if (_hasHistoryMarks() && !_hasSupersededSnapshots()) {
      return;
    }
    _db.execute('BEGIN IMMEDIATE');
    try {
      final isFirstStart = !_hasHistoryMarks();
      _dropSupersededSnapshots();
      if (isFirstStart) {
        _renumberStrandedChangesets();
        // A push cursor of the older relay may have passed a changeset it never sent. From zero,
        // the next reconciliation sends it. The upstream knows the others by their id, except an
        // earlier release that pruned its log, which takes them as new again: harmless.
        _db.execute('UPDATE reconcile_cursors SET pushCursor = 0');
        // One opaque mark per project, the replicas' own business.
        _db.execute('''
          CREATE TABLE history_marks (
            projectId TEXT PRIMARY KEY,
            mark TEXT NOT NULL
          );
        ''');
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Tell whether the database has the `history_marks` table.
  bool _hasHistoryMarks() => _db
      .select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'history_marks'")
      .isNotEmpty;

  /// Tell whether a project holds more than one snapshot.
  bool _hasSupersededSnapshots() => _db
      .select('SELECT 1 FROM snapshots GROUP BY projectId HAVING COUNT(*) > 1 LIMIT 1')
      .isNotEmpty;

  /// Delete every snapshot but one of each project, and flag that one as the latest.
  ///
  /// The one kept is the one already flagged, which is what joiners were served, or the one stored
  /// last when none is. How far each reaches is not compared: apps up to v0.5.1 numbered their
  /// snapshots from their own clock rather than from the log.
  void _dropSupersededSnapshots() {
    final rows = _db.select(
      'SELECT rowid AS id, projectId FROM snapshots ORDER BY isLatest, rowid',
    );
    final kept = {for (final row in rows) row['projectId'] as String: row['id'] as int};
    for (final row in rows) {
      if (kept[row['projectId']] != row['id']) {
        _db.execute('DELETE FROM snapshots WHERE rowid = ?', [row['id']]);
      }
    }
    for (final id in kept.values) {
      _db.execute('UPDATE snapshots SET isLatest = 1 WHERE rowid = ?', [id]);
    }
  }

  /// Number above the log, in their order, the changesets sitting at or below the position their
  /// project's snapshot reaches.
  ///
  /// An older relay deleted every changeset at or below a snapshot as it took it, then numbered the
  /// next ones from what was left, from 1 again when nothing was. So a changeset found there was
  /// appended after the snapshot, behind the cursors of the replicas and before the position a
  /// joiner reads from: nobody would read it. A replica that did read it reads it again, which
  /// changes nothing.
  void _renumberStrandedChangesets() {
    for (final row in _db.select('SELECT projectId FROM snapshots')) {
      final projectId = row['projectId'] as String;
      final stranded = _db.select(
        'SELECT sequence FROM changesets WHERE projectId = ? AND sequence <= ? ORDER BY sequence',
        [projectId, _latestSequenceUpTo(projectId)!.value],
      );
      var last = _highestSequenceNumber(projectId);
      for (final changeset in stranded) {
        last = last.next();
        _db.execute('UPDATE changesets SET sequence = ? WHERE projectId = ? AND sequence = ?', [
          last.value,
          projectId,
          changeset['sequence'],
        ]);
      }
    }
  }

  /// Copy the write-ahead log into the database and empty it, so that what was just overwritten
  /// does not stay in it. This does nothing for a database that has no such log.
  ///
  /// A connection reading the database keeps the log from being emptied, which is answered and not
  /// raised: the next write tries again ([_retryEmptyingWriteAheadLog]), and so does the next
  /// start.
  void _emptyWriteAheadLog() =>
      _isWriteAheadLogPending = _db.select('PRAGMA wal_checkpoint(TRUNCATE)').first['busy'] != 0;

  /// Empty the write-ahead log if it could not be the last time.
  void _retryEmptyingWriteAheadLog() {
    if (_isWriteAheadLogPending) {
      _emptyWriteAheadLog();
    }
  }

  /// Get the highest sequence number already given out for [projectId], or
  /// [OcptSequenceNumber.zero] when none was — so [append] always has a value to call `next()` on.
  ///
  /// The snapshot's own position counts too: an older relay emptied the log a snapshot covered, and
  /// numbering from the start again would put new changesets behind the cursors of the replicas.
  OcptSequenceNumber _highestSequenceNumber(String projectId) {
    final rows = _db.select('SELECT MAX(sequence) AS highest FROM changesets WHERE projectId = ?', [
      projectId,
    ]);
    final highest = rows.first['highest'] as int?;

    final logged = highest == null ? OcptSequenceNumber.zero : OcptSequenceNumber(highest);
    final covered = _latestSequenceUpTo(projectId);

    return covered != null && covered > logged ? covered : logged;
  }

  /// Get the opaque bytes [envelope] is stored as: its own JSON, UTF-8 encoded.
  Uint8List _encodeEnvelope(OcptChangesetEnvelope envelope) =>
      Uint8List.fromList(utf8.encode(jsonEncode(envelope.toJson())));

  /// Get the envelope stored as [bytes] by [_encodeEnvelope].
  OcptChangesetEnvelope _decodeEnvelope(Uint8List bytes) =>
      OcptChangesetEnvelope.fromJson(jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);

  /// Get the opaque bytes [descriptor] is stored as: its own JSON, UTF-8 encoded.
  Uint8List _encodeSnapshotDescriptor(OcptSnapshotDescriptor descriptor) =>
      Uint8List.fromList(utf8.encode(jsonEncode(descriptor.toJson())));

  /// Get the descriptor stored as [bytes] by [_encodeSnapshotDescriptor].
  OcptSnapshotDescriptor _decodeSnapshotDescriptor(Uint8List bytes) =>
      OcptSnapshotDescriptor.fromJson(jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);

  /// Create the tables of the store when they are not there yet.
  void _createSchemaIfAbsent() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS projects (
        projectId TEXT PRIMARY KEY,
        tokenHash TEXT NOT NULL,
        createdAt TEXT NOT NULL
      );
    ''');
    // changesetId is deliberately nullable, not NOT NULL: SQLite treats NULLs as distinct under a
    // UNIQUE constraint, so a legacy row with no changesetId (backfilled by the ALTER TABLE below,
    // never given a value) never collides with another legacy row, or with a real one — while
    // append() always supplies a real changesetId for every row it inserts from here on, which is
    // what actually makes the dedup in append() effective.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS changesets (
        projectId TEXT NOT NULL,
        sequence INTEGER NOT NULL,
        payload BLOB NOT NULL,
        changesetId TEXT,
        PRIMARY KEY (projectId, sequence),
        UNIQUE (projectId, changesetId)
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS snapshots (
        projectId TEXT NOT NULL,
        snapshotId TEXT NOT NULL,
        descriptor BLOB NOT NULL,
        bytes BLOB NOT NULL,
        isLatest INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (projectId, snapshotId)
      );
    ''');
    // Opaque, content-addressed bytes: blobId is the SHA-256 hex of bytes, checked by the caller.
    // Created like every other table, so a database written by an older relay simply gains it on
    // the next start; its absence never breaks the tables above.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS blobs (
        projectId TEXT NOT NULL,
        blobId TEXT NOT NULL,
        bytes BLOB NOT NULL,
        PRIMARY KEY (projectId, blobId)
      );
    ''');
    // What was deleted, so that a relay reconciling with this one deletes it too. Created like the
    // other tables, so an older database gains it on the next start.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS blob_deletions (
        projectId  TEXT NOT NULL,
        deletionId TEXT NOT NULL,
        blobId     TEXT NOT NULL,
        deletedAt  TEXT NOT NULL,
        mark       INTEGER NOT NULL,
        PRIMARY KEY (projectId, deletionId)
      );
    ''');
    // Relay-local bookkeeping only, never synchronised and never read by any route a replica
    // talks to: it exists purely so the reconcile client does not re-push or re-pull a whole log
    // on every run. `upstream` is the upstream relay's own base URI, stringified, so one set relay
    // reconciling several projects against the same upstream, or the same project against several
    // upstreams, keeps one row per pair.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS reconcile_cursors (
        upstream   TEXT NOT NULL,
        projectId  TEXT NOT NULL,
        pushCursor INTEGER NOT NULL DEFAULT 0,
        pullCursor INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (upstream, projectId)
      );
    ''');
    _migrateChangesetIdColumnIfAbsent();
  }

  /// Add the `changesetId` column to a `changesets` table created before this column existed —
  /// idempotent, so it is safe to call on every startup: a brand-new database already has the
  /// column from [_createSchemaIfAbsent]'s own `CREATE TABLE`, and this does nothing to it. A
  /// legacy database gets the column added, nullable, with every existing row backfilled to null —
  /// which [append]'s dedup simply treats as "not seen before", exactly as if those rows had never
  /// carried a `changesetId` at all. The `UNIQUE (projectId, changesetId)` constraint itself is not
  /// retrofitted onto a legacy table: the check-then-insert in [append] is what actually
  /// deduplicates, so a schema-level constraint added after the fact would only add risk (a legacy
  /// table could already hold non-null duplicates from other code paths) for no real benefit.
  void _migrateChangesetIdColumnIfAbsent() {
    final columns = _db.select('PRAGMA table_info(changesets)');
    final hasChangesetId = columns.any((row) => row['name'] == 'changesetId');
    if (!hasChangesetId) {
      _db.execute('ALTER TABLE changesets ADD COLUMN changesetId TEXT');
    }
  }

  /// Close the underlying database and release its resources. Call this once this store is no
  /// longer needed; nothing in this class re-opens it afterwards.
  void close() => _db.dispose();
}
