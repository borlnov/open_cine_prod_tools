// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

/// The transport a project's changeset engine exchanges its work through, exposing the five
/// operations `docs/adr/0009-offline-first-sync-through-a-domain-blind-relay.md` gives the relay:
/// append a changeset, read changesets since a sequence number, upload a snapshot, fetch the
/// latest snapshot, and a stream announcing new work has arrived. Three more serve the cleaning of
/// the history (`docs/adr/0047-a-device-cleans-what-the-relay-keeps.md`): [replaceChangeset],
/// [readHistoryMark] and [writeHistoryMark].
///
/// This interface speaks only `ocpt_sync_protocol`'s own wire types and opaque bytes — never a
/// table name, a column name or a domain model — so an implementation never has to know what a
/// changeset's [OcptChangesetEnvelope.payload] actually contains. `OcptFolderRemoteStorage` is the
/// desktop fallback over a plain directory; `OcptRelayRemoteStorage` talks HTTP and a WebSocket to
/// a relay.
///
/// Beside the changeset log, a transport moves **blobs**: opaque files keyed by the lowercase hex
/// SHA-256 of their bytes (`OcptBlobId`), which is how a photo reaches the other devices without
/// travelling through a changeset. [putBlob], [getBlob], [hasBlob], [listBlobs] and [deleteBlob]
/// answer an [OcptBlobStatus] and know nothing of what a blob holds.
///
/// The request/response operations never throw for a failure of the transport: they answer an
/// [OcptRemoteStorageStatus] — [OcptRemoteStorageStatus.rejected] when the relay answered with a
/// sync error, [OcptRemoteStorageStatus.unreachable] for everything else the transport hit — and
/// leave what to do about it (go offline, report an error) to the caller.
abstract interface class OcptRemoteStorage {
  /// Emit an event whenever new work — a changeset or a snapshot appended by another replica —
  /// becomes available.
  ///
  /// Nothing about an event is meaningful beyond its arrival: a listener reacts by calling
  /// [readSince] or [fetchLatestSnapshot] again, exactly as it would on a timer. The relay
  /// implementation drives this from its WebSocket route; a transport with no way to observe
  /// another replica's writes may emit nothing at all.
  Stream<void> get newWorkStream;

  /// Emit every opaque frame another replica sent through its own [sendPresence], in arrival
  /// order.
  ///
  /// Exactly as opaque to this interface as [sendPresence]'s own payload — this stream carries
  /// whatever a peer sent, unparsed, never a table name or a domain type. A transport with no way
  /// to receive a peer's frames (a folder, say) emits nothing at all, exactly as
  /// [newWorkStream] does in that case.
  Stream<String> get presenceStream;

  /// Append [envelope] to the project's changeset log and return the sequence number the
  /// transport assigned it.
  ///
  /// The assigned sequence number is a delivery cursor only — per ADR 0010, a merge never reads it
  /// to decide which of two column edits wins, since two different transports can assign the same
  /// project two independent sequences on the same day.
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  );

  /// Return every changeset appended after [cursor], oldest first.
  ///
  /// Returns an empty list, never an error, when [cursor] already names the last position in the
  /// log — a replica catching up after being offline calls this once and gets everything it
  /// missed in one page.
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  );

  /// Store [bytes] under [descriptor], making it the transport's latest snapshot.
  ///
  /// [descriptor] and [bytes] are opaque to this interface beyond [descriptor]'s own fields: what
  /// [bytes] decodes to, and how [OcptSnapshotDescriptor.contentDigest] was computed, is entirely
  /// the caller's concern.
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  );

  /// Return the transport's latest snapshot, paired with its own descriptor, or a successful
  /// answer with no value when no snapshot has ever been uploaded.
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot();

  /// Replace the content of the changeset the log holds at `changeset.sequenceNumber` by
  /// `changeset.envelope`, which carries the same `changesetId` and origin device: the way what a
  /// deleted person's data was in leaves the history the transport keeps.
  ///
  /// The changeset stays where it is in the log, so that a replica that has not read it yet still
  /// does. [replacedDigest] is the [OcptChangesetReplacement.digestOf] the changeset as it was
  /// read: when the log holds another content by now, nothing is written and the answer is
  /// [OcptRemoteStorageStatus.outdated], since what was made from an older content would write back
  /// what another replica took out. A transport that has no such call answers
  /// [OcptRemoteStorageStatus.unsupported].
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  });

  /// Return the project's history mark, or a successful answer with no value when it holds none.
  ///
  /// The mark is an opaque string a replica writes once it has cleaned the history, and compares
  /// with what it would write. A transport that keeps none answers
  /// [OcptRemoteStorageStatus.unsupported].
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark();

  /// Keep [mark] as the project's history mark, or forget the one held when [mark] is null. A
  /// transport that keeps none answers [OcptRemoteStorageStatus.unsupported].
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark);

  /// Store [bytes] as the blob [blobId] of the project, a lowercase hex SHA-256 of [bytes].
  ///
  /// Idempotent: a blob the project already holds is answered [OcptBlobStatus.ok]. A transport that
  /// refuses it for its size or its room answers [OcptBlobStatus.payloadTooLarge] or
  /// [OcptBlobStatus.quotaExceeded], and one with no blob calls [OcptBlobStatus.unsupported].
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes);

  /// Return the bytes of the blob [blobId], or [OcptBlobStatus.unknownBlob] when the project holds
  /// none under it, or [OcptBlobStatus.unsupported] for a transport with no blob calls.
  ///
  /// The bytes are not checked against [blobId] here: a caller that keeps them hashes them first.
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId);

  /// Tell whether the project holds the blob [blobId] without fetching it: [OcptBlobStatus.ok] when
  /// it does, [OcptBlobStatus.unknownBlob] when it does not, [OcptBlobStatus.unsupported] for a
  /// transport with no blob calls.
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId);

  /// Return the id of every blob the project holds, or [OcptBlobStatus.unsupported] for a transport
  /// with no blob calls: what a replica reconciles its own files against once it connects.
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs();

  /// Delete the blob [blobId] of the project: [OcptBlobStatus.ok] when it is gone, whether the
  /// transport held it or not, [OcptBlobStatus.unsupported] when the transport cannot delete.
  ///
  /// The last says nothing of the other blob calls, which such a transport may well answer. The
  /// blob is deleted whatever still refers to it, which is the caller's to check, and nothing
  /// forbids putting it again.
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId);

  /// Send [opaquePayload] to this project's other replicas, over the same channel [newWorkStream]
  /// listens on.
  ///
  /// [opaquePayload] is exactly that to this interface — a string this transport moves without
  /// reading: today's only caller is presence, but nothing here names it, so the relay this method
  /// talks to never learns what the payload means. A transport with no peer to reach (a folder,
  /// say) drops the call silently — never throws — and the same holds while a networked transport
  /// is disconnected: the next call carries current state again, so nothing is lost that a caller
  /// needs to react to.
  void sendPresence(String opaquePayload);
}
