// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// A relay that does not deliver the changesets at [hidden] sequence numbers to the replica that
/// reads it: what a replica sees of a relay whose earlier changeset has not reached it yet.
class _HidingStorage implements OcptRemoteStorage {
  /// The relay the replica really talks to.
  final OcptRemoteStorage inner;

  /// The sequence numbers it does not get.
  final Set<int> hidden;

  /// Get the stream of the relay it hides nothing of.
  @override
  Stream<void> get newWorkStream => inner.newWorkStream;

  /// Get the presence stream of the relay.
  @override
  Stream<String> get presenceStream => inner.presenceStream;

  /// Class constructor
  _HidingStorage(this.inner, this.hidden);

  /// Append [envelope] to the relay.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) => inner.append(envelope);

  /// Read the changesets since [cursor], without the hidden ones.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async {
    final read = await inner.readSince(cursor);
    final all = read.value;

    return all == null
        ? read
        : ResultWithStatus(
            status: read.status,
            value: [
              for (final entry in all)
                if (!hidden.contains(entry.sequenceNumber.value)) entry,
            ],
          );
  }

  /// Upload the snapshot to the relay.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) => inner.uploadSnapshot(descriptor, bytes);

  /// Fetch the latest snapshot of the relay.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() => inner.fetchLatestSnapshot();

  /// Forward the blob to the wrapped transport.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) =>
      inner.putBlob(blobId, bytes);

  /// Forward the read to the wrapped transport.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) =>
      inner.getBlob(blobId);

  /// Forward the check to the wrapped transport.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) => inner.hasBlob(blobId);

  /// Forward the deletion to the wrapped transport.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) => inner.deleteBlob(blobId);

  /// Forward the listing to the wrapped transport.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() => inner.listBlobs();

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) async => const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) async =>
      const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Send the presence frame to the relay.
  @override
  void sendPresence(String opaquePayload) => inner.sendPresence(opaquePayload);
}

/// Run the scenarios of concurrent writes of the same column: three devices, two relays, a
/// restore, an older build's changeset.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_field_scenarios_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<void> settle(List<OcptSyncReplica> all, {OcptRemoteStorage? storage}) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(storage ?? relay);
      }
    }
  }

  Future<OcptSyncReplica> join(OcptSyncReplica from, String id) async {
    final copy = await from.copyTo(id, File('${tempDir.path}/$id.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return copy;
  }

  Future<List<OcptSyncReplica>> shared(int count) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);

    return [
      a,
      for (var i = 1; i < count; i++) await join(a, 'device-${String.fromCharCode(97 + i)}'),
    ];
  }

  test(
    'three devices writing one column apart converge, and every value that lost is told',
    () async {
      final all = await shared(3);
      for (final replica in all) {
        await replica.setColumns('shots', 'shot-1', {'framing': 'from ${replica.deviceId}'});
      }
      await settle(all);
      final count = await relayChangesetCount(relay);
      await settle(all);

      final final0 = await all[0].read('shots', 'shot-1', 'framing');
      for (final replica in all) {
        expect(await replica.read('shots', 'shot-1', 'framing'), final0);
      }
      await expectSameConflicts(all);
      final losers = {
        for (final c in await all[0].conflictsOf(OcptSyncConflictKind.fieldOverwritten))
          all[0].loserValue(c),
      };
      expect(
        {for (final r in all) 'from ${r.deviceId}'}.difference({final0}),
        losers,
        reason: "every value that did not stay is a conflict's loser",
      );
      expect(await relayChangesetCount(relay), count, reason: 'quiet once settled');
    },
  );

  test('a value that lost and is overwritten again, knowingly, raises nothing more', () async {
    final all = await shared(2);
    await all[0].setColumns('shots', 'shot-1', {'framing': 'from A'});
    await all[1].setColumns('shots', 'shot-1', {'framing': 'from B'});
    await settle(all);
    expect(await all[0].conflicts(), hasLength(1));

    await all[1].setColumns('shots', 'shot-1', {'framing': 'B again'});
    await settle(all);
    await all[0].setColumns('shots', 'shot-1', {'framing': 'A again'});
    await settle(all);

    expect(await all[0].conflicts(), hasLength(1));
    expect(await all[1].read('shots', 'shot-1', 'framing'), 'A again');
    await expectSameConflicts(all);
  });

  test(
    'an undo back to the value the other side holds raises nothing; to another, one conflict',
    () async {
      final all = await shared(2);
      await all[0].setColumns('shots', 'shot-1', {'framing': 'x'});
      await all[0].setColumns('shots', 'shot-1', {'framing': ''});
      await all[1].setColumns('shots', 'shot-1', {'framing': ''});
      await settle(all);
      expect(await all[0].conflicts(), isEmpty);

      await all[0].setColumns('shots', 'shot-1', {'notes': 'x'});
      await all[0].setColumns('shots', 'shot-1', {'notes': ''});
      await all[1].setColumns('shots', 'shot-1', {'notes': 'y'});
      await settle(all);
      expect(await all[0].conflicts(), hasLength(1));
      await expectSameConflicts(all);
    },
  );

  test('a row created on one side only, and a scene both sides created, raise nothing', () async {
    final all = await shared(2);
    await all[0].insertShot('shot-2');
    await all[0].save('INT. HOUSE - DAY\n\nAction.');
    await all[1].save('INT. HOUSE - DAY\n\nAction.');
    await settle(all);

    expect(await all[0].conflicts(), isEmpty);
    expect(await all[1].conflicts(), isEmpty);
    expect(await all[1].read('shots', 'shot-2', 'is_deleted'), 0);
    expect(await all[0].liveSceneIds(), await all[1].liveSceneIds());
  });

  test('a changeset that does not say what its writer had seen raises nothing', () async {
    final all = await shared(2);
    await all[1].setColumns('shots', 'shot-1', {'framing': 'from B'});
    final changeset = const OcptChangeset(
      fieldStamps: [
        OcptFieldStamp(
          tableName: 'shots',
          rowId: 'shot-1',
          columnName: 'framing',
          value: 'from an older build',
          version: 9999,
          deviceId: 'device-old',
        ),
      ],
    );

    final applied = await all[1].changesetService.mergeService.applyChangeset(
      fileDatabase: all[1].database,
      changeset: changeset,
    );

    expect(applied.status.isSuccess, isTrue);
    expect(await all[1].read('shots', 'shot-1', 'framing'), 'from an older build');
    expect(await all[1].conflicts(), isEmpty);
  });

  test('a device only says it knows what it applied: a changeset it has not received leaves a '
      'hole, and the replica that wrote into it still detects', () async {
    final all = await shared(2);
    final a = all[0];
    final b = all[1];
    await a.setColumns('shots', 'shot-1', {'framing': 'from A'});
    await a.sync(relay);
    final first = (await relay.readSince(OcptSequenceNumber.zero)).value!.last;
    await a.setColumns('shots', 'shot-1', {'notes': 'A notes'});
    await a.sync(relay);

    // B reaches the second changeset of A through its relay, and not the first.
    final hiding = _HidingStorage(relay, {first.sequenceNumber.value});
    await b.sync(hiding);
    expect(await b.read('shots', 'shot-1', 'notes'), 'A notes');
    expect(await b.read('shots', 'shot-1', 'framing'), isNot('from A'));

    await b.setColumns('shots', 'shot-1', {'framing': 'from B'});
    await b.sync(hiding);
    final written = (await relay.readSince(OcptSequenceNumber.zero)).value!.last;
    final carried = OcptChangeset.decode(written.envelope.payload);
    final framingStamp = (await a.database.select(a.database.ocptRowFieldVersionsTable).get())
        .firstWhere((s) => s.columnName == 'framing' && s.deviceId == 'device-a');
    final notesStamp = (await a.database.select(a.database.ocptRowFieldVersionsTable).get())
        .firstWhere((s) => s.columnName == 'notes' && s.deviceId == 'device-a');
    final knownOfA = carried.knowledge!['device-a']!;

    expect(knownOfA.contains(notesStamp.version), isTrue);
    expect(knownOfA.contains(framingStamp.version), isFalse, reason: 'it holds a hole');

    await settle(all);
    for (final replica in all) {
      expect(await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten), hasLength(1));
    }
    await expectSameConflicts(all);
  });

  test('two relays: what one carried and the other carries again raises nothing twice', () async {
    final all = await shared(3);
    final second = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay2')..createSync());
    await all[0].setColumns('shots', 'shot-1', {'framing': 'from A'});
    await all[1].setColumns('shots', 'shot-1', {'framing': 'from B'});
    await all[2].setColumns('shots', 'shot-1', {'framing': 'from C'});
    // A and B meet through the first relay, B and C through the second, every one through both.
    for (var round = 0; round < 3; round++) {
      for (final replica in all) {
        await replica.sync(relay);
        await replica.sync(second, relayId: 'relay-2');
      }
    }

    final count = await relayChangesetCount(relay) + await relayChangesetCount(second);
    for (var round = 0; round < 2; round++) {
      for (final replica in all) {
        await replica.sync(relay);
        await replica.sync(second, relayId: 'relay-2');
      }
    }

    final value = await all[0].read('shots', 'shot-1', 'framing');
    for (final replica in all) {
      expect(await replica.read('shots', 'shot-1', 'framing'), value);
    }
    await expectSameConflicts(all);
    expect(await relayChangesetCount(relay) + await relayChangesetCount(second), count);
  });

  test(
    'a restore on one side while the other edits tells the journal and raises no card',
    () async {
      final a = await OcptSyncReplica.first('device-a');
      replicas.add(a);
      await a.database
          .into(a.database.ocptProjectInfoTable)
          .insert(
            OcptProjectInfoTableCompanion.insert(
              name: 'Movie',
              createdAt: DateTime.utc(2026),
              appVersionAtCreation: '0.1.0',
              pageFormat: OcptPageFormat.a4,
              settingsJson: const Value('{}'),
            ),
          );
      await a.insertShot('shot-1');
      await a.setColumns('shots', 'shot-1', {'framing': 'v1 framing', 'notes': 'v1 notes'});
      final versions = OcptProjectVersionsService(
        logger: const SilentLogger(),
        codec: const OcptProjectVersionCodec(logger: SilentLogger()),
        screenplayService: a.screenplayService,
      );
      const margins = FountainPageMargins(
        leftInches: 1.5,
        rightInches: 1,
        topInches: 0.75,
        bottomInches: 1.25,
      );
      final v1 = await versions
          .createVersion(
            database: a.database,
            name: 'v1',
            note: '',
            appVersion: '0.1.0',
            deviceId: 'device-a',
            pageMargins: margins,
          )
          .valueOrFail;
      await a.setColumns('shots', 'shot-1', {'framing': 'v2 framing', 'notes': 'v2 notes'});
      await a.sync(relay);
      final b = await join(a, 'device-b');
      final all = [a, b];

      await b.setColumns('shots', 'shot-1', {'framing': 'B framing', 'notes': 'B notes'});
      final restored = await versions.restoreVersion(
        database: a.database,
        id: v1.id,
        safetyVersionName: 'before',
        appVersion: '0.1.0',
        deviceId: 'device-a',
        pageMargins: margins,
      );
      expect(restored.status, OcptProjectRestoreStatus.ok);
      await settle(all);

      expect(
        await a.read('shots', 'shot-1', 'framing'),
        await b.read('shots', 'shot-1', 'framing'),
      );
      expect(await a.read('shots', 'shot-1', 'notes'), await b.read('shots', 'shot-1', 'notes'));
      for (final replica in all) {
        expect(await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
        expect(await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete), isEmpty);
        expect((await replica.fieldConflicts()).conflicts, isEmpty);
        expect((await replica.fieldConflicts()).journal, isNotEmpty);
      }
      await expectSameConflicts(all);
      final count = await relayChangesetCount(relay);
      await settle(all);
      expect(await relayChangesetCount(relay), count);
    },
  );

  test('the engine path never raises: both sides save the same text over a shot', () async {
    final all = await shared(2);
    await all[0].save('INT. HOUSE - DAY\n\nAction.\n\nEXT. STREET - NIGHT\n\nMore.');
    await settle(all);
    await all[0].save('INT. HOUSE - DAY\n\nAction, A.\n\nEXT. STREET - NIGHT\n\nMore.');
    await all[1].save('INT. HOUSE - DAY\n\nAction.\n\nEXT. STREET - NIGHT\n\nMore, B.');
    await settle(all);

    for (final replica in all) {
      expect(
        (await replica.conflicts()).where(
          (row) =>
              row.kind != OcptSyncConflictKind.screenplayHunk &&
              row.kind != OcptSyncConflictKind.screenplayFullText,
        ),
        isEmpty,
      );
    }
    expect(jsonEncode(await all[0].text()), jsonEncode(await all[1].text()));
  });
}
