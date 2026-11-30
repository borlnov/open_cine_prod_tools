// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the test of what the flush before a changeset costs when a backlog is applied while a
/// field is being typed in.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('a backlog of two hundred changesets flushes once for the whole pull', () async {
    final tempDir = await createRelayDirectory('ocpt_flush_backlog_');
    addTearDown(() => tempDir.delete(recursive: true));
    final relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    final a = await OcptSyncReplica.first('device-a');
    addTearDown(a.close);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    addTearDown(b.close);
    await b.sync(relay);
    for (var i = 0; i < 200; i++) {
      await b.setColumns('shots', 'shot-1', {'notes': 'note $i'});
      await b.changesetService.pushLocalEdits(
        database: b.database,
        storage: relay,
        relayId: 'relay-1',
        deviceId: b.deviceId,
      );
    }

    // The flush stands for a write of what is being typed, and the reload of the mode that follows.
    var flushes = 0;
    final watch = Stopwatch()..start();
    await a.sync(
      relay,
      beforeApply: () async {
        flushes++;
        await a.setColumns('shots', 'shot-1', {'framing': 'typed $flushes'});
      },
    );
    watch.stop();

    // ignore: avoid_print
    print('MEASURE flushes=$flushes elapsedMs=${watch.elapsedMilliseconds}');
    expect(await a.read('shots', 'shot-1', 'notes'), 'note 199');
    expect(flushes, 1, reason: 'one flush, hence at most one reload of the mode, for the pull');
  });
}
