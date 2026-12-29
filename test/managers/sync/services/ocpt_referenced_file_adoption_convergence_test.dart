// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../on_set_photo_test_doubles.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of the copy of referenced pictures met by another device's writes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_image_adoption_sync_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// The absolute path every replica's rows name.
  String originalPath() => p.join(tempDir.path, 'drawing.jpg');

  String projectFileOf(OcptSyncReplica replica) =>
      p.join(tempDir.path, replica.deviceId, 'movie.ocpt');

  /// Seed a shot with a panel and a set with a plan, both naming the file of the user's.
  Future<void> seed(OcptSyncReplica a) async {
    File(originalPath()).writeAsBytesSync(testJpegBytes());
    await a.insertShot('shot-1');
    await a.insertLocation('loc-1');
    await a.insertRow(
      a.database.ocptSetsTable,
      'set-1',
      OcptSetsTableCompanion.insert(id: 'set-1', locationId: 'loc-1', name: 'Kitchen'),
    );
    for (final (id, kind) in [
      ('asset-panel', OcptAssetKind.storyboardPanelImage),
      ('asset-plan', OcptAssetKind.floorPlanUnderlay),
    ]) {
      await a.insertRow(
        a.database.ocptAssetsTable,
        id,
        OcptAssetsTableCompanion.insert(
          id: id,
          kind: kind,
          path: originalPath(),
          addedAt: DateTime.utc(2026, 3),
        ),
      );
    }
    await a.insertRow(
      a.database.ocptStoryboardPanelsTable,
      'panel-1',
      OcptStoryboardPanelsTableCompanion.insert(
        id: 'panel-1',
        shotId: 'shot-1',
        imageAssetId: const Value('asset-panel'),
      ),
    );
    await a.insertRow(
      a.database.ocptFloorPlanSetsTable,
      'set-1',
      OcptFloorPlanSetsTableCompanion.insert(
        id: 'set-1',
        underlayAssetId: const Value('asset-plan'),
      ),
    );
  }

  /// Pair [replica] with a relay, as a shared project is.
  Future<void> pair(OcptSyncReplica replica) => replica.database
      .into(replica.database.ocptSyncPairingsTable)
      .insertOnConflictUpdate(
        OcptSyncPairingsTableCompanion.insert(
          projectId: 'project-1',
          relayBaseUrl: 'https://relay.example.org/',
        ),
      );

  /// Two devices sharing one project. Unless [isPathStamped], the paths are those of rows that
  /// carry no stamp of their writer, which any device holding the file copies.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared({bool isPathStamped = false}) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await seed(a);
    await a.sync(relay);
    if (!isPathStamped) {
      await (a.database.delete(a.database.ocptRowFieldVersionsTable)..where(
            (table) => table.targetTableName.equals('assets') & table.columnName.equals('path'),
          ))
          .go();
    }
    await pair(a);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await pair(b);
    await b.sync(relay);

    return (a, b);
  }

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 3; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  Future<List<String>> adopt(OcptSyncReplica replica) async {
    final service = OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async => replica.deviceId,
      encoder: FakeOwnedImageEncoder(),
      joinedProjects: _noneJoined,
    );

    return (await service
        .adopt(database: replica.database, projectFilePath: projectFileOf(replica))
        .valueOrFail);
  }

  /// Expect no conflict, open or told in the journal, on any replica.
  Future<void> expectNothingTold(List<OcptSyncReplica> all) async {
    for (final replica in all) {
      expect(
        [for (final row in await replica.conflicts()) '${row.kind.name} ${row.columnName}'],
        isEmpty,
        reason: replica.deviceId,
      );
    }
  }

  Future<void> expectSame(List<OcptSyncReplica> all, String id) async {
    for (final column in [
      'path',
      'label',
      'content_digest',
      'thumbnail_digest',
      'byte_length',
      'is_deleted',
    ]) {
      expect(
        await all.last.read('assets', id, column),
        await all.first.read('assets', id, column),
        reason: column,
      );
    }
  }

  test('two devices with the same files copy at once and nothing is told', () async {
    final (a, b) = await shared();

    expect(await adopt(a), ['asset-panel', 'asset-plan']);
    expect(await adopt(b), ['asset-panel', 'asset-plan']);
    await settle([a, b]);

    await expectNothingTold([a, b]);
    await expectSame([a, b], 'asset-panel');
    await expectSame([a, b], 'asset-plan');
    expect(await a.read('assets', 'asset-panel', 'path'), startsWith('assets/asset-panel/'));
  });

  test(
    'two devices holding different files under one path copy at once and nothing is told',
    () async {
      final (a, b) = await shared();

      await adopt(a);
      File(originalPath()).writeAsBytesSync(testJpegBytes(width: 90, red: 10));
      await adopt(b);
      await settle([a, b]);

      await expectNothingTold([a, b]);
      await expectSame([a, b], 'asset-panel');
      for (final replica in [a, b]) {
        final path = (await replica.read('assets', 'asset-panel', 'path'))! as String;
        final digest = (await replica.read('assets', 'asset-panel', 'content_digest'))! as String;
        expect(
          path,
          ocptOwnedImageRelativePath(assetId: 'asset-panel', contentDigest: digest),
          reason: replica.deviceId,
        );
      }
    },
  );

  test('only the device that named a file copies it, and the other receives the copy', () async {
    final (a, b) = await shared(isPathStamped: true);

    expect(await adopt(b), isEmpty);
    expect(await adopt(a), ['asset-panel', 'asset-plan']);
    await settle([a, b]);

    await expectNothingTold([a, b]);
    await expectSame([a, b], 'asset-panel');
    expect(await b.read('assets', 'asset-panel', 'path'), startsWith('assets/asset-panel/'));
  });

  for (final copierSyncsFirst in [true, false]) {
    final order = copierSyncsFirst ? 'the copy goes first' : 'the other write goes first';

    /// Let A copy and B do [write], then sync both, and expect nothing to be told.
    Future<(OcptSyncReplica, OcptSyncReplica)> meet(
      Future<void> Function(OcptSyncReplica b) write,
    ) async {
      final (a, b) = await shared();
      await adopt(a);
      await write(b);
      await settle(copierSyncsFirst ? [a, b] : [b, a]);
      await expectNothingTold([a, b]);

      return (a, b);
    }

    test('an image replaced while another device copies it wins, silently ($order)', () async {
      late String replacement;
      final (a, b) = await meet((b) async {
        final image = testEncodedPhoto(source: testJpegBytes(width: 40))!;
        replacement =
            await OcptStoryboardService(
                  logger: const SilentLogger(),
                  assetsService: OcptAssetsService(
                    logger: const SilentLogger(),
                    deviceId: () async => b.deviceId,
                  ),
                  deviceId: () async => b.deviceId,
                  joinedProjects: _noneJoined,
                )
                .replacePanelImage(
                  database: b.database,
                  panelId: 'panel-1',
                  projectFilePath: projectFileOf(b),
                  image: image,
                  label: 'new.jpg',
                )
                .valueOrFail;
      });

      for (final replica in [a, b]) {
        expect(await replica.read('storyboard_panels', 'panel-1', 'image_asset_id'), replacement);
        expect(await replica.read('assets', 'asset-panel', 'is_deleted'), 1);
        expect(await replica.read('assets', replacement, 'is_deleted'), 0);
      }
    });

    test('an underlay replaced while another device copies it wins, silently ($order)', () async {
      late String replacement;
      final (a, b) = await meet((b) async {
        replacement =
            await OcptFloorPlanService(
                  logger: const SilentLogger(),
                  assetsService: OcptAssetsService(
                    logger: const SilentLogger(),
                    deviceId: () async => b.deviceId,
                  ),
                  deviceId: () async => b.deviceId,
                  joinedProjects: _noneJoined,
                )
                .setSetUnderlay(
                  database: b.database,
                  setId: 'set-1',
                  projectFilePath: projectFileOf(b),
                  image: testEncodedPhoto(source: testJpegBytes(width: 40))!,
                  label: 'new.jpg',
                  xM: 0,
                  yM: 0,
                  widthM: 1,
                  heightM: 1,
                )
                .valueOrFail;
      });

      for (final replica in [a, b]) {
        expect(await replica.read('floor_plan_sets', 'set-1', 'underlay_asset_id'), replacement);
        expect(await replica.read('assets', 'asset-plan', 'is_deleted'), 1);
      }
    });

    test(
      'an image removed while another device copies it stays removed, silently ($order)',
      () async {
        final (a, b) = await meet((b) => b.deleteRow('assets', 'asset-panel'));

        for (final replica in [a, b]) {
          expect(await replica.read('assets', 'asset-panel', 'is_deleted'), 1);
        }
      },
    );

    test(
      'a shot deleted while another device copies its image is told to nobody ($order)',
      () async {
        await meet((b) async {
          await b.shotListService.deleteShot(database: b.database, shotId: 'shot-1').okOrFail;
        });
      },
    );
  }
}
