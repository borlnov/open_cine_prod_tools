// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:act_foundation/act_foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

/// What takes the data of the deleted people out of the changesets a transport keeps
/// (`docs/adr/0047-a-device-cleans-what-the-relay-keeps.md`): who was deleted, the mark that says
/// the history was cleaned of them, and the blanking of one changeset, which is the one
/// [OcptErasureScrub] applies to the changesets a replica keeps parked.
abstract final class OcptHistoryErasureOps {
  /// The version of the blanking rule, written in front of a mark: a later rule that takes more
  /// out raises it, so that every history is cleaned again.
  static const _ruleVersion = 1;

  /// What a mark reads as: the version of its rule, then the digest of the ids.
  static final _markPattern = RegExp(r'^v(\d{1,9}):(.+)$');

  /// Get the ids of the people whose data is taken out of a history: what `person_erasures`, the
  /// fact every replica shares, holds. A `local_erasures` row with no fact may be stale (a version
  /// restore of an earlier release brought the person back), and is never acted on.
  static Future<Set<String>> erasedIdsOf(OcptProjectDatabase database) async =>
      (await OcptErasureScrub.erasedIdsOf(database)).toSet();

  /// Get the ids of everyone [database] has any record of having deleted, the local ones included:
  /// what may still have to become a fact.
  static Future<Set<String>> recordedIdsOf(OcptProjectDatabase database) async => {
    ...await erasedIdsOf(database),
    for (final row in await database.customSelect('SELECT person_id FROM local_erasures').get())
      row.read<String>('person_id'),
  };

  /// Let the event loop run once [slice] has held it for a few frames' time, and start it over.
  ///
  /// Blanking reads the database, whose answers come back without ever leaving the microtask
  /// queue: a long log would otherwise hold the interface until its end.
  static Future<void> breathe(Stopwatch slice) async {
    if (slice.elapsedMilliseconds >= 30) {
      await Future<void>.delayed(Duration.zero);
      slice.reset();
    }
  }

  /// Get the mark of a history cleaned of [erasedIds]: the rule's version and the SHA-256 of the
  /// ids in order.
  static String markOf(Set<String> erasedIds) {
    final sorted = erasedIds.toList()..sort();

    return 'v$_ruleVersion:${sha256.convert(utf8.encode(sorted.join('\n')))}';
  }

  /// Tell whether a history whose mark is [held] needs no cleaning of [erasedIds]: it holds this
  /// rule's mark for them, or a later rule's. A device of an earlier rule that cleaned over a
  /// later one would be cleaned over in turn, for ever. A later rule's mark for other people, and
  /// a mark that cannot be read, cover nothing.
  static bool covers(String? held, Set<String> erasedIds) {
    final read = held == null ? null : _markPattern.firstMatch(held);
    final mark = markOf(erasedIds);

    return read != null &&
        int.parse(read.group(1)!) >= _ruleVersion &&
        mark.endsWith(':${read.group(2)}');
  }

  /// Get [entry] with what concerns [erasedIds] blanked, or null when it holds nothing of them.
  static Future<OcptStoredChangeset?> blanked({
    required OcptProjectDatabase database,
    required OcptStoredChangeset entry,
    required Set<String> erasedIds,
  }) async {
    final envelope = entry.envelope;
    final payload = await OcptErasureScrub.stripPayload(
      database: database,
      payload: envelope.payload,
      erasedIds: erasedIds,
    );

    return payload == null
        ? null
        : OcptStoredChangeset(
            sequenceNumber: entry.sequenceNumber,
            envelope: OcptChangesetEnvelope(
              changesetId: envelope.changesetId,
              originDeviceId: envelope.originDeviceId,
              lamport: envelope.lamport,
              createdAt: envelope.createdAt,
              payload: payload,
              protocolFormat: envelope.protocolFormat,
            ),
          );
  }

  /// Blank on [storage] the [entries] just read that hold data of a deleted person, whether they
  /// were applied or parked: what a device that was away pushed reaches the transport after its
  /// history was cleaned.
  ///
  /// The mark is forgotten before the first replacement, so that a replacement that does not go
  /// through leaves a history the next cleaning goes over again. When a replacement does not reach
  /// the relay, or was made from a content replaced since, the position of its changeset is
  /// answered and the reader must not move past it: a cleaning that read the log before this
  /// changeset arrived may write its mark afterwards, and nothing else would come back to it. A
  /// relay that refuses a call or lacks it holds nothing back.
  ///
  /// A changeset whose blanking raises does not stop the others: the mark is forgotten, and its
  /// position is answered only when the relay is out of reach, since one that always raises must
  /// not hold the reader for ever. Nothing is raised.
  static Future<OcptSequenceNumber?> blankRead({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required List<OcptStoredChangeset> entries,
    required MixinActLogger logger,
  }) async {
    OcptSequenceNumber? heldBack;
    try {
      heldBack = await _blank(database, storage, entries, logger);
    } catch (error, stackTrace) {
      _warn(logger, error, stackTrace);
    }

    return heldBack;
  }

  /// Warn that a changeset could not be cleaned, saying nothing of what it holds.
  static void _warn(MixinActLogger logger, Object error, StackTrace stackTrace) => logger.w(
    'A changeset just read could not be cleaned: ${error.runtimeType}',
    null,
    stackTrace,
  );

  /// Do the work of [blankRead], raising what concerns no changeset in particular.
  static Future<OcptSequenceNumber?> _blank(
    OcptProjectDatabase database,
    OcptRemoteStorage storage,
    List<OcptStoredChangeset> entries,
    MixinActLogger logger,
  ) async {
    final erasedIds = await erasedIdsOf(database);
    if (erasedIds.isEmpty) {
      return null;
    }

    OcptSequenceNumber? heldBack;
    var isMarkForgotten = false;

    // Forget the mark unless it already is, and answer how that went.
    Future<OcptRemoteStorageStatus> forgetMark() async {
      var status = OcptRemoteStorageStatus.ok;
      if (!isMarkForgotten) {
        status = (await storage.writeHistoryMark(null)).status;
        isMarkForgotten = status.isSuccess;
      }

      return status;
    }

    final slice = Stopwatch()..start();
    for (final entry in entries) {
      await breathe(slice);
      OcptRemoteStorageStatus? status;
      var hasRaised = false;
      try {
        final next = await blanked(database: database, entry: entry, erasedIds: erasedIds);
        if (next != null) {
          status = await forgetMark();
          if (status != OcptRemoteStorageStatus.unsupported) {
            status = (await storage.replaceChangeset(
              next,
              replacedDigest: OcptChangesetReplacement.digestOf(entry.envelope),
            )).status;
          }
        }
      } catch (error, stackTrace) {
        _warn(logger, error, stackTrace);
        hasRaised = true;
      }

      if (hasRaised) {
        if (await forgetMark() == OcptRemoteStorageStatus.unreachable) {
          heldBack ??= entry.sequenceNumber;
        }
      } else if (status == OcptRemoteStorageStatus.unsupported) {
        return null;
      } else if (status == OcptRemoteStorageStatus.unreachable ||
          status == OcptRemoteStorageStatus.outdated) {
        return heldBack ?? entry.sequenceNumber;
      }
    }

    return heldBack;
  }
}
