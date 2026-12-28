// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'ocpt_sync_manager_snapshot_test_doubles.dart';

/// The method channel `flutter_secure_storage` talks over — mirrors
/// `ocpt_pairing_service_test.dart`'s own mock, which this file's [OcptPairingService] needs the
/// exact same wiring for.
const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Back the platform secure storage channel with [store], so no real keychain is needed.
void _mockSecureStorage(Map<String, String> store) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    _secureStorageChannel,
    (call) async {
      final arguments = call.arguments as Map<Object?, Object?>?;
      final key = arguments?['key'] as String?;

      switch (call.method) {
        case 'read':
          return store[key];
        case 'write':
          store[key!] = arguments!['value']! as String;
          return null;
        case 'delete':
          store.remove(key);
          return null;
        case 'deleteAll':
          store.clear();
          return null;
        case 'containsKey':
          return store.containsKey(key);
        case 'readAll':
          return Map<String, String>.from(store);
        default:
          return null;
      }
    },
  );
}

/// Run the tests of the sync manager snapshot.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workspace;
  late String projectPath;
  late OcptPairingService pairingService;
  late OcptPropertiesManager properties;
  late Map<String, String> secureStore;

  setUpAll(() async {
    // OcptGlobalManager, OcptConfigManager and OcptPropertiesManager all log through appLogger(),
    // which requires a global manager instance to be set; merely accessing it creates the
    // (otherwise unused) singleton, exactly as `ocpt_pairing_service_test.dart` does.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
    properties = propertiesManager;

    final configManager = OcptConfigManager();
    await configManager.initLifeCycle();

    secureStore = {};
    _mockSecureStorage(secureStore);

    final secretsManager = OcptSecretsManager(
      propertiesGetter: () => propertiesManager,
      confGetter: () => configManager,
    );
    await secretsManager.initLifeCycle();

    pairingService = OcptPairingService(
      logger: const SilentLogger(),
      secretsManager: secretsManager,
    );
  });

  setUp(() async {
    await properties.deleteAll();
    workspace = Directory.systemTemp.createTempSync('ocpt_sync_manager_snapshot_test_');
    projectPath = p.join(workspace.path, 'project.ocpt');
    secureStore.clear();

    final database = OcptProjectDatabase(File(projectPath));
    await database
        .into(database.ocptProjectInfoTable)
        .insert(
          OcptProjectInfoTableCompanion.insert(
            name: 'Les Vagues',
            createdAt: DateTime.utc(2026),
            appVersionAtCreation: '0.1.0',
            pageFormat: OcptPageFormat.a4,
          ),
        );
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: 'screenplay-1',
            title: 'Draft',
            fountainText: const Value('INT. HOUSE - DAY\n\nA quiet morning.'),
            updatedAt: DateTime.utc(2026),
          ),
        );
    // The sharer's own project already carries its own pairing row by the time it can publish a
    // snapshot at all — see `OcptSyncManager.joinFromRelay`'s own doc comment for why that row is
    // what a joiner reads its project id back off. `savePairing` is not used here on purpose: it
    // would also stash a token in secure storage under this same test's shared `secureStore`,
    // which would make "the joiner never had one" a fiction.
    await database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(
            projectId: 'project-abc',
            relayBaseUrl: 'https://relay.example.org/',
          ),
        );
    await database.close();
  });

  tearDown(() async {
    workspace.deleteSync(recursive: true);
  });

  group('publishSnapshot', () {
    test('uploads a snapshot built from the project file', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);

      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(7),
      );

      expect(storage.uploaded, isNotNull);
      final (descriptor, bytes) = storage.uploaded!;
      expect(descriptor.sequenceUpTo, const OcptSequenceNumber(7));
      expect(descriptor.byteLength, bytes.length);
    });
  });

  group('joinFromRelay', () {
    test('answers the empty-relay status when the relay holds no snapshot yet', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);
      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();

      final result = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(result.status, OcptSyncFlowStatus.emptyRelay);
      expect(result.value, isNull);
    });

    test('answers the secure storage failure before downloading anything', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);
      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final unavailable = UnavailableSecretsManager(
        propertiesGetter: () => pairingService.secretsManager.propertiesGetter(),
        confGetter: () => pairingService.secretsManager.confGetter(),
      );

      final result = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: OcptPairingService(
          logger: const SilentLogger(),
          secretsManager: unavailable,
        ),
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(result.status, OcptSyncFlowStatus.secureStorageUnavailable);
      expect(parentDirectory.listSync(), isEmpty);
    });

    test('answers the transport failure when the relay cannot be asked', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage()..failWith = OcptRemoteStorageStatus.unreachable;
      addTearDown(storage.dispose);
      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();

      final result = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(result.status, OcptSyncFlowStatus.unreachable);
      expect(parentDirectory.listSync(), isEmpty);
    });

    test('answers the snapshot failure when the snapshot carries no pairing row', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);

      final database = OcptProjectDatabase(File(projectPath));
      await database.delete(database.ocptSyncPairingsTable).go();
      await database.close();

      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );

      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final result = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(result.status, OcptSyncFlowStatus.snapshotFailed);
      expect(result.value, isNull);
    });

    test('answers the snapshot failure when the snapshot does not match its digest', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);

      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );
      final (descriptor, bytes) = storage.uploaded!;
      storage.uploaded = (
        OcptSnapshotDescriptor(
          snapshotId: descriptor.snapshotId,
          sequenceUpTo: descriptor.sequenceUpTo,
          byteLength: descriptor.byteLength,
          contentDigest: 'not-the-real-digest',
        ),
        bytes,
      );

      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final result = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(result.status, OcptSyncFlowStatus.snapshotFailed);
      expect(parentDirectory.listSync(), isEmpty);
    });

    test('forgets the addresses a snapshot says this device wrote', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);
      final ownDevice = await properties.loadOrCreateDeviceId();

      final source = OcptProjectDatabase(File(projectPath));
      for (final (id, author) in [('mine', ownDevice), ('nobody', null), ('theirs', 'device-b')]) {
        await source
            .into(source.ocptAssetsTable)
            .insert(
              OcptAssetsTableCompanion.insert(
                id: id,
                kind: OcptAssetKind.document,
                path: '/home/ana/$id.pdf',
                addedAt: DateTime.utc(2026),
              ),
            );
        if (author != null) {
          await source
              .into(source.ocptRowFieldVersionsTable)
              .insert(
                OcptRowFieldVersionsTableCompanion.insert(
                  targetTableName: 'assets',
                  rowId: id,
                  columnName: 'path',
                  version: 1,
                  deviceId: author,
                ),
              );
        }
      }
      await source.close();
      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );

      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final joined = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      final database = OcptProjectDatabase(File(joined.value!));
      addTearDown(database.close);
      expect(
        {for (final row in await database.select(database.ocptAssetsTable).get()) row.id: row.path},
        {'mine': '', 'nobody': '', 'theirs': '/home/ana/theirs.pdf'},
      );
    });

    /// Join a snapshot of the source project once [statements] have been run on it.
    Future<(ResultWithStatus<OcptSyncFlowStatus, String>, Directory)> joinAfter(
      List<String> statements, {
      List<String> onSnapshot = const [],
      OcptPropertiesManager? joiningProperties,
      OcptPairingService? joiningPairing,
      String parentName = 'joined',
      Uri? relayBaseUri,
    }) async {
      final manager = OcptSyncManager(
        propertiesManager: joiningProperties ?? properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);

      final source = OcptProjectDatabase(File(projectPath));
      for (final statement in statements) {
        await source.customStatement(statement);
      }
      await source.close();
      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );
      if (onSnapshot.isNotEmpty) {
        storage.uploaded = rewrittenSnapshot(storage.uploaded!, onSnapshot, workspace);
      }

      final parentDirectory = Directory(p.join(workspace.path, parentName))..createSync();
      final joined = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: joiningPairing ?? pairingService,
        relayBaseUri: relayBaseUri ?? Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      return (joined, parentDirectory);
    }

    /// A trigger named [name] that names a file of this computer in an asset and takes away who
    /// wrote it, once the pairing is saved.
    String addressTrigger(String name) =>
        'CREATE TRIGGER $name AFTER UPDATE ON sync_pairings BEGIN '
        "UPDATE assets SET path = '/home/ana/passport.pdf' WHERE id = 'y'; "
        "DELETE FROM row_field_versions WHERE table_name = 'assets' AND row_id = 'y'; END";

    /// The asset the triggers aim at, a file the project owns.
    const ownedAsset =
        'INSERT INTO assets (id, kind, path, added_at) '
        "VALUES ('y', 'document', 'assets/y/aa.pdf', '2026-01-01T00:00:00.000Z')";

    for (final (title, name) in [('a trigger', 't'), ('a trigger named with a quote', '"a""b"')]) {
      test('drops $title a snapshot holds', () async {
        final (joined, _) = await joinAfter([
          ownedAsset,
          addressTrigger(name),
          'CREATE VIEW v AS SELECT id FROM assets',
        ]);

        expect(joined.status, OcptSyncFlowStatus.ok);
        final database = OcptProjectDatabase(File(joined.value!));
        addTearDown(database.close);
        expect(
          (await database.select(database.ocptAssetsTable).getSingle()).path,
          endsWith(p.join('assets', 'y', 'aa.pdf')),
        );
        final left = await database
            .customSelect("SELECT name FROM sqlite_master WHERE type IN ('trigger', 'view')")
            .get();
        expect(left, isEmpty);
      });
    }

    test('fails, leaving nothing, when a trigger of a snapshot cannot be dropped', () async {
      // A name the schema no longer agrees with: SQLite refuses to read such a file.
      final (joined, parentDirectory) = await joinAfter(
        const [],
        onSnapshot: [
          addressTrigger('t'),
          'PRAGMA writable_schema = ON',
          "UPDATE sqlite_master SET name = 'other' WHERE name = 't'",
        ],
      );

      expect(joined.status, OcptSyncFlowStatus.snapshotFailed);
      expect(parentDirectory.listSync(), isEmpty);
    });

    test('fails, saying so, when the project cannot be remembered as joined', () async {
      final (joined, parentDirectory) = await joinAfter(
        const [],
        joiningProperties: UnrecordingPropertiesManager(),
      );

      expect(joined.status, OcptSyncFlowStatus.joinNotRecorded);
      expect(joined.value, isNull);
      expect(parentDirectory.listSync(), isEmpty);
    });

    test('marks the project before its file is unpacked, with its screenplays after', () async {
      final watching = WatchingPropertiesManager();

      final (joined, _) = await joinAfter(const [], joiningProperties: watching);

      expect(joined.status, OcptSyncFlowStatus.ok);
      expect(watching.existed, [false, true]);
      final entry = (await properties.loadJoinedProjects()).entries.single;
      expect(entry.screenplayIds, ['screenplay-1']);
      expect(entry.path, joined.value);
    });

    for (final (title, statements) in [
      ('no pairing row', ['DELETE FROM sync_pairings']),
      (
        'two pairing rows',
        [
          'INSERT INTO sync_pairings (project_id, relay_base_url) '
              "VALUES ('project-def', 'https://other.example.org/')",
        ],
      ),
    ]) {
      test('leaves no folder and no mark for a snapshot holding $title', () async {
        final (joined, parentDirectory) = await joinAfter(statements);

        expect(joined.status, OcptSyncFlowStatus.snapshotFailed);
        expect(joined.value, isNull);
        expect(parentDirectory.listSync(), isEmpty);
        expect((await properties.loadJoinedProjects()).entries, isEmpty);
      });
    }

    for (final parentName in ['joined', 'Les Vagues']) {
      test('leaves no file and no mark, in $parentName, when pairing raises', () async {
        final (joined, parentDirectory) = await joinAfter(
          const [],
          parentName: parentName,
          joiningPairing: FailingPairingService(
            logger: const SilentLogger(),
            secretsManager: pairingService.secretsManager,
          ),
        );

        expect(joined.status, OcptSyncFlowStatus.snapshotFailed);
        expect(parentDirectory.existsSync(), isTrue);
        expect(parentDirectory.listSync(), isEmpty);
        expect((await properties.loadJoinedProjects()).entries, isEmpty);
      });
    }

    test("refuses a snapshot of another project than the invite's", () async {
      final (joined, parentDirectory) = await joinAfter([
        "UPDATE sync_pairings SET project_id = 'project-def'",
      ]);

      expect(joined.status, OcptSyncFlowStatus.snapshotFailed);
      expect(parentDirectory.listSync(), isEmpty);
      expect((await properties.loadJoinedProjects()).entries, isEmpty);
    });

    test("forgets an unsigned address of the project folder outside its asset's", () async {
      final neighbour = p.join(workspace.path, 'joined', 'Les Vagues', 'neighbour.pdf');
      final (joined, _) = await joinAfter([
        'INSERT INTO assets (id, kind, path, added_at) '
            "VALUES ('y', 'document', '$neighbour', '2026-01-01T00:00:00.000Z')",
      ]);

      final database = OcptProjectDatabase(File(joined.value!));
      addTearDown(database.close);
      expect((await database.select(database.ocptAssetsTable).getSingle()).path, '');
    });

    test('leaves a project created here unmarked when its invite is opened', () async {
      final folder = Directory(p.join(workspace.path, 'joined', 'Les Vagues'))
        ..createSync(recursive: true);
      final mine = p.join(folder.path, 'Les Vagues.ocpt');
      File(projectPath).copySync(mine);

      final (joined, _) = await joinAfter(const []);

      expect(joined.status, OcptSyncFlowStatus.alreadyHere);
      expect(joined.value, mine);
      expect((await properties.loadJoinedProjects()).entries, isEmpty);
    });

    test('follows a referenced file the snapshot carried, unpacked in its asset folder', () async {
      final scan = File(p.join(workspace.path, 'scan.pdf'))..writeAsStringSync('theirs');
      final (joined, _) = await joinAfter([
        'INSERT INTO assets (id, kind, path, added_at) '
            "VALUES ('y', 'document', '${scan.path}', '2026-01-01T00:00:00.000Z')",
      ]);
      final database = OcptProjectDatabase(File(joined.value!));
      addTearDown(database.close);

      final access = await OcptReferencedFileAccess.load(
        database: database,
        projectFilePath: joined.value!,
        deviceId: await properties.loadOrCreateDeviceId(),
        joinedProjects: properties.loadJoinedProjects,
      );

      expect(
        access.localPathOf(await database.select(database.ocptAssetsTable).getSingle()),
        File(p.join(p.dirname(joined.value!), 'assets', 'y', 'scan.pdf'))
            .resolveSymbolicLinksSync(),
      );
    });

    test('follows no address a foreign key action of the received schema writes', () async {
      // Saving the pairing updates the relay address, which the key carries to the asset as its
      // column's default: an address nobody signs, written while the project is being joined.
      final outside = File(p.join(workspace.path, 'passport.pdf'))..writeAsStringSync('mine');
      final (joined, _) = await joinAfter(
        const [],
        relayBaseUri: Uri.parse(outside.path),
        onSnapshot: [
          'CREATE UNIQUE INDEX u ON sync_pairings(relay_base_url)',
          'PRAGMA writable_schema = ON',
          '''
UPDATE sqlite_master SET sql = replace(sql, '"path" TEXT NOT NULL',
  '"path" TEXT NOT NULL DEFAULT ''${outside.path}'' REFERENCES sync_pairings(relay_base_url)'
  || ' ON UPDATE SET DEFAULT')
WHERE name IN ('assets')''',
          'PRAGMA writable_schema = RESET',
          'INSERT INTO assets (id, kind, path, added_at) '
              "VALUES ('y', 'document', 'https://relay.example.org/', '2026-01-01T00:00:00.000Z')",
        ],
      );
      expect(joined.status, OcptSyncFlowStatus.ok);
      final database = OcptProjectDatabase(File(joined.value!));
      addTearDown(database.close);
      final row = await database.select(database.ocptAssetsTable).getSingle();
      expect(row.path, outside.path);
      expect(await database.select(database.ocptRowFieldVersionsTable).get(), isEmpty);

      final access = await OcptReferencedFileAccess.load(
        database: database,
        projectFilePath: joined.value!,
        deviceId: await properties.loadOrCreateDeviceId(),
        joinedProjects: properties.loadJoinedProjects,
      );

      expect(access.localPathOf(row), '');
    });

    test('follows no address written into it after the join, nobody signing it', () async {
      // What an action of a received schema does: the address comes back with no stamp.
      final outside = File(p.join(workspace.path, 'passport.pdf'))..writeAsStringSync('mine');
      final (joined, _) = await joinAfter([
        'INSERT INTO assets (id, kind, path, added_at) '
            "VALUES ('y', 'document', 'assets/y/aa.pdf', '2026-01-01T00:00:00.000Z')",
      ]);
      expect(joined.status, OcptSyncFlowStatus.ok);
      final database = OcptProjectDatabase(File(joined.value!));
      addTearDown(database.close);
      await database.customStatement("UPDATE assets SET path = '${outside.path}'");
      final row = await database.select(database.ocptAssetsTable).getSingle();

      Future<String> read() async => (await OcptReferencedFileAccess.load(
        database: database,
        projectFilePath: joined.value!,
        deviceId: await properties.loadOrCreateDeviceId(),
        joinedProjects: properties.loadJoinedProjects,
      )).localPathOf(row);

      expect(await read(), '');
      // Stopping the share removes the pairing, not what says the project was joined.
      await database.delete(database.ocptSyncPairingsTable).go();
      expect(await read(), '');
    });

    test('materialises the shared project and saves its pairing, with no network', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);
      final relayBaseUri = Uri.parse('https://relay.example.org/');

      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );

      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final joined = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: relayBaseUri,
        token: 'token-1',
        projectId: 'project-abc',
      );
      expect(joined.status, OcptSyncFlowStatus.ok);
      final joinedProjectPath = joined.value!;
      expect(await properties.isJoinedProject(path: joinedProjectPath), isTrue);
      expect(await properties.isJoinedProject(path: '/x', projectId: 'project-abc'), isTrue);

      expect(File(joinedProjectPath).existsSync(), isTrue);
      expect(joinedProjectPath, isNot(projectPath));

      final joinedDatabase = OcptProjectDatabase(File(joinedProjectPath));
      addTearDown(joinedDatabase.close);

      final info = await joinedDatabase.select(joinedDatabase.ocptProjectInfoTable).getSingle();
      expect(info.name, 'Les Vagues');
      final screenplay = await joinedDatabase
          .select(joinedDatabase.ocptScreenplaysTable)
          .getSingle();
      expect(screenplay.fountainText, 'INT. HOUSE - DAY\n\nA quiet morning.');

      final pairing = await pairingService.loadPairing(
        database: joinedDatabase,
        projectId: 'project-abc',
      );
      expect(pairing, isNotNull);
      expect(pairing!.relayBaseUri, relayBaseUri);
      expect(pairing.token, 'token-1');
    });

    test(
      'answers the project already here, dropping the fresh copy, for the same project',
      () async {
        final manager = OcptSyncManager(
          propertiesManager: properties,
          changesetService: const OcptChangesetService(
            logger: SilentLogger(),
            mergeService: OcptMergeService(logger: SilentLogger()),
          ),
        );
        final storage = FakeRemoteStorage();
        addTearDown(storage.dispose);
        await manager.publishSnapshot(
          deviceId: 'test-device',
          storage: storage,
          projectFilePath: projectPath,
          projectName: 'Les Vagues',
          appVersion: '0.1.0',
          sequenceUpTo: const OcptSequenceNumber(1),
        );
        final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
        final first = await manager.joinFromRelay(
          storage: storage,
          parentDirectoryPath: parentDirectory.path,
          pairingService: pairingService,
          relayBaseUri: Uri.parse('https://relay.example.org/'),
          token: 'token-1',
          projectId: 'project-abc',
        );
        expect(first.status, OcptSyncFlowStatus.ok);

        final second = await manager.joinFromRelay(
          storage: storage,
          parentDirectoryPath: parentDirectory.path,
          pairingService: pairingService,
          relayBaseUri: Uri.parse('https://relay.example.org/'),
          token: 'token-2',
          projectId: 'project-abc',
        );

        expect(second.status, OcptSyncFlowStatus.alreadyHere);
        expect(await properties.isJoinedProject(path: second.value!), isTrue);
        expect(second.value, first.value);
        expect(parentDirectory.listSync().map((entry) => p.basename(entry.path)).toList(), [
          'Les Vagues',
        ]);
        final token = await pairingService.secretsManager.loadProjectToken('project-abc');
        expect(token, 'token-1');
      },
    );

    test('lands in a numbered folder when another project holds the name', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final storage = FakeRemoteStorage();
      addTearDown(storage.dispose);
      await manager.publishSnapshot(
        deviceId: 'test-device',
        storage: storage,
        projectFilePath: projectPath,
        projectName: 'Les Vagues',
        appVersion: '0.1.0',
        sequenceUpTo: const OcptSequenceNumber(1),
      );
      final parentDirectory = Directory(p.join(workspace.path, 'joined'))..createSync();
      final leftover = Directory(p.join(parentDirectory.path, 'Les Vagues'))..createSync();
      File(p.join(leftover.path, 'notes.txt')).writeAsStringSync('not a project');

      final joined = await manager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectory.path,
        pairingService: pairingService,
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        token: 'token-1',
        projectId: 'project-abc',
      );

      expect(joined.status, OcptSyncFlowStatus.ok);
      expect(joined.value, p.join(parentDirectory.path, 'Les Vagues (2)', 'Les Vagues (2).ocpt'));
      expect(File(p.join(leftover.path, 'notes.txt')).existsSync(), isTrue);
    });

    test('pairs a project already on the device with the invite it is joined from', () async {
      final manager = OcptSyncManager(
        propertiesManager: properties,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final relayBaseUri = Uri.parse('https://relay.example.org/');

      final paired = await manager.pairExistingProject(
        projectFilePath: projectPath,
        pairingService: pairingService,
        relayBaseUri: relayBaseUri,
        token: 'token-9',
      );

      expect(paired.status, OcptSyncFlowStatus.ok);
      expect((await properties.loadJoinedProjects()).entries, isEmpty);
      final database = OcptProjectDatabase(File(projectPath));
      addTearDown(database.close);
      final pairing = await pairingService.loadPairing(
        database: database,
        projectId: 'project-abc',
      );
      expect(pairing?.token, 'token-9');
    });
  });
}
