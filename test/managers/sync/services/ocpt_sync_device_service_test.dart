// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the names the devices of a shared project go by.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const service = OcptSyncDeviceService(logger: SilentLogger());

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_sync_device_service_test_');
    relay = OcptFolderRemoteStorage(tempDir);
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<OcptSyncReplica> first() async {
    final replica = await OcptSyncReplica.first('device-0');
    replicas.add(replica);

    return replica;
  }

  test('a name is written once, and a blank one writes nothing', () async {
    final replica = await first();

    await service
        .writeOwnName(database: replica.database, deviceId: 'device-0', name: ' ')
        .okOrFail;
    expect(await service.loadNames(database: replica.database).valueOrFail, isEmpty);

    await service
        .writeOwnName(database: replica.database, deviceId: 'device-0', name: ' Julie ')
        .okOrFail;
    await service
        .writeOwnName(database: replica.database, deviceId: 'device-0', name: 'Julie')
        .okOrFail;

    expect(await service.loadNames(database: replica.database).valueOrFail, {'device-0': 'Julie'});
    final stamps = await replica.database.select(replica.database.ocptRowFieldVersionsTable).get();
    expect(stamps.where((stamp) => stamp.targetTableName == 'sync_devices'), isNotEmpty);
  });

  test('a changed name replaces the old one, and every replica reads it', () async {
    final a = await first();
    await a.save('INT. HOUSE - DAY\n\nAction.');
    await a.sync(relay);
    final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);

    await service.writeOwnName(database: a.database, deviceId: 'device-0', name: 'Julie').okOrFail;
    await service
        .writeOwnName(database: b.database, deviceId: 'device-1', name: 'Tablette')
        .okOrFail;
    await a.sync(relay);
    await b.sync(relay);
    await a.sync(relay);
    expect(await service.loadNames(database: b.database).valueOrFail, {
      'device-0': 'Julie',
      'device-1': 'Tablette',
    });

    await service
        .writeOwnName(database: a.database, deviceId: 'device-0', name: 'Julie D.')
        .okOrFail;
    await a.sync(relay);
    await b.sync(relay);

    expect((await service.loadNames(database: b.database).valueOrFail)['device-0'], 'Julie D.');
  });

  test('a session writes the name of its device when it starts', () async {
    final a = await first();
    final session = OcptSyncSession(
      logger: const SilentLogger(),
      projectId: 'project',
      database: a.database,
      deviceId: 'device-0',
      relayId: 'relay-1',
      storage: relay,
      changesetService: a.changesetService,
      deviceService: service,
      deviceName: () async => 'Julie',
    );

    await session.prepareDevice();
    await session.stop();

    expect(await service.loadNames(database: a.database).valueOrFail, {'device-0': 'Julie'});
  });

  test('a blank name clears the name written before, on this replica and on the others', () async {
    final a = await first();
    await a.save('INT. HOUSE - DAY\n\nAction.');
    await a.sync(relay);
    final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await service.writeOwnName(database: a.database, deviceId: 'device-0', name: 'Julie').okOrFail;
    await a.sync(relay);
    await b.sync(relay);
    expect(await service.loadNames(database: b.database).valueOrFail, {'device-0': 'Julie'});

    await service.writeOwnName(database: a.database, deviceId: 'device-0', name: '  ').okOrFail;
    await a.sync(relay);
    await b.sync(relay);

    expect(await service.loadNames(database: a.database).valueOrFail, isEmpty);
    expect(await service.loadNames(database: b.database).valueOrFail, isEmpty);
  });
}
