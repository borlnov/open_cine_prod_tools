// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_adopt_referenced_images.dart';

/// A projects manager copying the pictures a test names, one event loop turn apart.
class _AdoptingProjectsManager extends Fake implements OcptProjectsManager {
  /// The ids copied by the next run.
  final List<String> ids;

  /// Told after each copy, with what was announced so far.
  final void Function()? afterEach;

  /// Class constructor
  _AdoptingProjectsManager(this.ids, {this.afterEach});

  /// Tell each of [ids] to [onAdopted].
  @override
  Future<OcptDatabaseResult<List<String>>> adoptReferencedImages({
    void Function(String assetId)? onAdopted,
  }) async {
    for (final id in ids) {
      onAdopted?.call(id);
      await Future<void>.delayed(Duration.zero);
      afterEach?.call();
    }

    return OcptDatabaseResult(status: OcptDatabaseStatus.ok, value: ids);
  }
}

/// A sync manager recording what it is told.
class _RecordingSyncManager extends Fake implements OcptSyncManager {
  /// The groups of assets whose sending started, in order.
  final announced = <List<String>>[];

  /// The changes told to the modes.
  final changes = <OcptAppliedChanges>[];

  /// What holds back the sending of a group until a test lets it go.
  Completer<void>? gate;

  /// Record [assetIds], and answer once the gate lets it.
  @override
  Future<void> announceAssetsAdded(List<String> assetIds) async {
    announced.add(assetIds);
    await gate?.future;
  }

  /// Record [changes].
  @override
  void announceLocalChanges(OcptAppliedChanges changes) => this.changes.add(changes);
}

/// Run the tests of [ocptAdoptReferencedImages].
void main() {
  const assetsChanged = OcptAppliedChanges(tableNames: {'assets'}, screenplayIds: {});

  test('a short run sends its copies together and has the modes read once', () async {
    final syncManager = _RecordingSyncManager();
    final during = <int>[];

    final run = await ocptAdoptReferencedImages(
      projectsManager: _AdoptingProjectsManager([
        'a',
        'b',
      ], afterEach: () => during.add(syncManager.changes.length)),
      syncManager: syncManager,
      reloadInterval: const Duration(hours: 1),
    );

    expect(run.status, OcptDatabaseStatus.ok);

    expect(syncManager.announced, [
      ['a', 'b'],
    ]);
    expect(during, [0, 0]);
    expect(syncManager.changes, [assetsChanged]);
  });

  test('a long run is read again along the way', () async {
    final syncManager = _RecordingSyncManager();

    final run = await ocptAdoptReferencedImages(
      projectsManager: _AdoptingProjectsManager(['a', 'b']),
      syncManager: syncManager,
      reloadInterval: Duration.zero,
    );

    expect(run.status, OcptDatabaseStatus.ok);

    expect(syncManager.changes, [assetsChanged, assetsChanged]);
    expect(syncManager.announced, [
      ['a'],
      ['b'],
    ]);
  });

  test('the files of one group are sent before those of the next', () async {
    final syncManager = _RecordingSyncManager()..gate = Completer<void>();

    final run = ocptAdoptReferencedImages(
      projectsManager: _AdoptingProjectsManager(['a', 'b']),
      syncManager: syncManager,
      reloadInterval: Duration.zero,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(syncManager.announced, [
      ['a'],
    ]);
    syncManager.gate!.complete();
    final done = await run;

    expect(done.status, OcptDatabaseStatus.ok);
    expect(syncManager.announced, [
      ['a'],
      ['b'],
    ]);
  });

  test('a run that copies nothing says nothing', () async {
    final syncManager = _RecordingSyncManager();

    final run = await ocptAdoptReferencedImages(
      projectsManager: _AdoptingProjectsManager(const []),
      syncManager: syncManager,
    );

    expect(run.status, OcptDatabaseStatus.ok);

    expect(syncManager.announced, isEmpty);
    expect(syncManager.changes, isEmpty);
  });
}
