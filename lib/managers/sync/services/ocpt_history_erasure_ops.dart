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
  /// out changes it, so that every history is cleaned again.
  static const _ruleVersion = 'v1';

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

  /// Get the mark of a history cleaned of [erasedIds]: the rule's version and the SHA-256 of the
  /// ids in order.
  static String markOf(Set<String> erasedIds) {
    final sorted = erasedIds.toList()..sort();

    return '$_ruleVersion:${sha256.convert(utf8.encode(sorted.join('\n')))}';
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
  /// through (a connection that drops) leaves a history the next cleaning goes over again. Nothing
  /// is raised: the reading it follows does not depend on it.
  static Future<void> blankRead({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required List<OcptStoredChangeset> entries,
    required MixinActLogger logger,
  }) async {
    try {
      await _blank(database, storage, entries);
    } catch (error, stackTrace) {
      logger.w(
        'A changeset just read could not be cleaned: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }
  }

  /// Do the work of [blankRead], raising whatever goes wrong.
  static Future<void> _blank(
    OcptProjectDatabase database,
    OcptRemoteStorage storage,
    List<OcptStoredChangeset> entries,
  ) async {
    final erasedIds = await erasedIdsOf(database);
    if (erasedIds.isEmpty) {
      return;
    }

    var isMarkForgotten = false;
    for (final entry in entries) {
      final next = await blanked(database: database, entry: entry, erasedIds: erasedIds);
      if (next == null) {
        continue;
      }

      if (!isMarkForgotten) {
        final forgotten = await storage.writeHistoryMark(null);
        if (forgotten.status == OcptRemoteStorageStatus.unsupported) {
          return;
        }
        isMarkForgotten = true;
      }

      final replaced = await storage.replaceChangeset(next);
      if (replaced.status == OcptRemoteStorageStatus.unsupported ||
          replaced.status == OcptRemoteStorageStatus.unreachable) {
        return;
      }
    }
  }
}
