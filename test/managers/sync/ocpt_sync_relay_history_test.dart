// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'services/ocpt_field_conflict_test_doubles.dart';
import 'services/ocpt_sync_replica_test_doubles.dart';

/// The method channel `flutter_secure_storage` talks over.
const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// The id of the shared project.
const _projectId = 'project-1';

/// The token of the shared project.
const _token = 'token-1';

/// The enrolment secret of both relays.
const _secret = 'secret';

/// One relay served in-process over a real socket.
class _Relay {
  /// The storage of the relay.
  final OcptRelayStore store;

  /// The socket the relay is served on.
  final HttpServer server;

  /// Get the address of the relay.
  Uri get baseUri => Uri.parse('http://localhost:${server.port}');

  /// Class constructor
  _Relay(this.store, this.server);

  /// Open a transport to the shared project on this relay.
  OcptRelayRemoteStorage open() => OcptRelayRemoteStorage(
    logger: const SilentLogger(),
    relayBaseUri: baseUri,
    projectId: _projectId,
    token: _token,
    enrolmentSecret: _secret,
  );

  /// Close the server and its storage.
  Future<void> stop() async {
    await server.close(force: true);
    store.close();
  }

  /// Serve a new, empty relay.
  static Future<_Relay> start() async {
    final store = OcptRelayStore(':memory:');
    final server = await shelf_io.serve(
      OcptRelayServer(store: store, enrolmentSecret: _secret).handler,
      'localhost',
      0,
    );

    return _Relay(store, server);
  }
}

/// Run the tests of what a relay keeps for a device that was away.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptPairingService pairingService;
  late OcptPropertiesManager properties;
  late Directory directory;
  late HttpOverrides? previousOverrides;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
    final configManager = OcptConfigManager();
    await configManager.initLifeCycle();

    final secureStore = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _secureStorageChannel,
      (call) async {
        final arguments = call.arguments as Map<Object?, Object?>?;
        final key = arguments?['key'] as String?;
        switch (call.method) {
          case 'read':
            return secureStore[key];
          case 'write':
            secureStore[key!] = arguments!['value']! as String;
            return null;
          case 'delete':
            secureStore.remove(key);
            return null;
          case 'containsKey':
            return secureStore.containsKey(key);
          default:
            return null;
        }
      },
    );
    final secretsManager = OcptSecretsManager(
      propertiesGetter: () => properties,
      confGetter: () => configManager,
    );
    await secretsManager.initLifeCycle();
    pairingService = OcptPairingService(
      logger: const SilentLogger(),
      secretsManager: secretsManager,
    );
  });

  setUp(() {
    // `flutter test` installs a global HttpOverrides that fails every real request.
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    directory = Directory.systemTemp.createTempSync('ocpt_relay_history_');
  });

  tearDown(() {
    directory.deleteSync(recursive: true);
    HttpOverrides.global = previousOverrides;
  });

  test('a device that was offline receives what was written before a relay switch', () async {
    final prep = await _Relay.start();
    addTearDown(prep.stop);
    final set = await _Relay.start();
    addTearDown(set.stop);

    final seed = await OcptSyncReplica.first('device-seed');
    addTearDown(seed.close);
    await seed.insertProjectInfo();
    final aPath = '${directory.path}/a.ocpt';
    final a = await seed.copyTo('device-a', File(aPath));
    addTearDown(a.close);
    await pairingService.savePairing(
      database: a.database,
      projectId: _projectId,
      relayBaseUri: prep.baseUri,
      token: _token,
    );

    Future<void> sync(OcptSyncReplica replica) async {
      final storage = prep.open();
      await replica.sync(storage, relayId: prep.baseUri.toString());
      storage.dispose();
    }

    Future<void> write(OcptSyncReplica replica, String id) => replica.insertRow(
      replica.database.ocptPeopleTable,
      id,
      OcptPeopleTableCompanion.insert(id: id, firstName: Value(id)),
    );

    await write(a, 'first');
    await sync(a);
    final b = await a.copyTo('device-b', File('${directory.path}/b.ocpt'));
    addTearDown(b.close);
    final c = await a.copyTo('device-c', File('${directory.path}/c.ocpt'));
    addTearDown(c.close);

    // B is away from here. C writes, and A reads it before switching relay.
    await write(c, 'from-c');
    await sync(c);
    await sync(a);

    final manager = OcptSyncManager(
      propertiesManager: properties,
      pairingService: pairingService,
      changesetService: const OcptChangesetService(
        logger: SilentLogger(),
        mergeService: OcptMergeService(logger: SilentLogger()),
      ),
    );
    for (final relay in [set, prep]) {
      final moved = await manager.repointProjectToRelay(
        database: a.database,
        projectId: _projectId,
        projectFilePath: aPath,
        projectName: 'Movie',
        appVersion: '0.1.0',
        relayBaseUri: relay.baseUri,
        enrolmentSecret: _secret,
        deviceId: 'device-a',
      );
      await manager.stopSyncSession();
      expect(moved.status, OcptSyncFlowStatus.ok);
    }

    await sync(b);

    final people = await b.database.select(b.database.ocptPeopleTable).get();
    expect({for (final person in people) person.id}, {'first', 'from-c'});
  });

  test('a change read again, after newer ones, alters nothing and raises no conflict', () async {
    final relay = await _Relay.start();
    addTearDown(relay.stop);
    final a = await OcptSyncReplica.first('device-a');
    addTearDown(a.close);
    await a.insertProjectInfo();
    final b = await a.copyTo('device-b', File('${directory.path}/b.ocpt'));
    addTearDown(b.close);
    final storage = relay.open();
    addTearDown(storage.dispose);

    await a.insertRow(
      a.database.ocptPeopleTable,
      'ada',
      OcptPeopleTableCompanion.insert(id: 'ada', firstName: const Value('Ada')),
    );
    await a.sync(storage);
    await b.sync(storage);
    await b.setColumns('people', 'ada', {'first_name': 'Grace'});
    await b.sync(storage);
    await a.sync(storage);
    final before = await b.database.select(b.database.ocptPeopleTable).get();

    // A fresh cursor reads the whole log again, as a renumbered changeset is read again.
    await b.sync(storage, relayId: 'read-again');

    expect(await b.database.select(b.database.ocptPeopleTable).get(), before);
    expect(before.single.firstName, 'Grace');
    expect(await b.conflicts(), isEmpty);
    expect(await b.changesetService.parkedSummary(database: b.database), (
      count: 0,
      dominantReason: null,
    ));
  });
}
