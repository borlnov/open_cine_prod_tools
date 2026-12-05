// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_file_probe_ops.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_project_sharing_probe.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_sharing.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Run the tests of [OcptSyncFileProbeOps].
void main() {
  late Directory tempDir;
  late LogsHelper logger;

  setUpAll(() {
    OcptGlobalManager.instance;
    logger = buildOcptLogsHelper('probe_ops_test');
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_probe_ops_test_');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  /// Write a project-like file at `<tempDir>/Film.ocpt`, holding a `sync_pairings` table with the
  /// [pairings] given as project id and relay address.
  String writeProject(List<(String, String)> pairings) {
    final path = p.join(tempDir.path, 'Film.ocpt');
    final database = sqlite3.open(path)
      ..execute(
        'CREATE TABLE sync_pairings (project_id TEXT NOT NULL, relay_base_url TEXT NOT NULL)',
      );
    for (final (id, url) in pairings) {
      database.execute('INSERT INTO sync_pairings VALUES (?, ?)', [id, url]);
    }
    database.dispose();

    return path;
  }

  /// Leave the relay store a host keeps beside the project at [path].
  void leaveRelayStore(String path) =>
      File(p.setExtension(path, '.relay.sqlite')).writeAsStringSync('');

  test('a file with no pairing is not shared', () {
    final path = writeProject([]);

    expect(OcptSyncFileProbeOps.probe(path, logger), OcptProjectSharingProbe.notShared);
  });

  test('a paired file with no relay store is synced, with its relay-side id', () {
    final path = writeProject([('relay-id', 'https://relay.example.org/')]);

    expect(
      OcptSyncFileProbeOps.probe(path, logger),
      const OcptProjectSharingProbe(sharing: OcptProjectSharing.synced, relayProjectId: 'relay-id'),
    );
  });

  test('a file paired with the loopback relay and a store beside it is hosted', () {
    final path = writeProject([('relay-id', 'http://localhost:51234')]);
    leaveRelayStore(path);

    expect(
      OcptSyncFileProbeOps.probe(path, logger),
      const OcptProjectSharingProbe(sharing: OcptProjectSharing.hosted, relayProjectId: 'relay-id'),
    );
  });

  test('a file once hosted here and now switched to a remote relay is synced', () {
    final path = writeProject([('relay-id', 'https://relay.example.org/')]);
    leaveRelayStore(path);

    expect(OcptSyncFileProbeOps.probe(path, logger).sharing, OcptProjectSharing.synced);
  });

  test('a loopback pairing without a store is synced', () {
    final path = writeProject([('relay-id', 'http://127.0.0.1:51234')]);

    expect(OcptSyncFileProbeOps.probe(path, logger).sharing, OcptProjectSharing.synced);
  });

  test('a missing file is not shared', () {
    final path = p.join(tempDir.path, 'Absent.ocpt');

    expect(OcptSyncFileProbeOps.probe(path, logger), OcptProjectSharingProbe.notShared);
  });

  test('a file that is not a database is not shared', () {
    final path = p.join(tempDir.path, 'Corrupt.ocpt');
    File(path).writeAsStringSync('this is not a database' * 50);

    expect(OcptSyncFileProbeOps.probe(path, logger), OcptProjectSharingProbe.notShared);
  });

  test('a file holding several pairings is not shared', () {
    final path = writeProject([
      ('a', 'https://one.example.org/'),
      ('b', 'https://two.example.org/'),
    ]);

    expect(OcptSyncFileProbeOps.probe(path, logger), OcptProjectSharingProbe.notShared);
  });
}
