// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;

import '../../ocpt_result_expectations.dart';
import 'services/ocpt_field_conflict_test_doubles.dart';
import 'services/ocpt_sync_replica_test_doubles.dart';

/// The method channel `flutter_secure_storage` talks over.
const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// The id of the shared project.
const ocptHistoryProjectId = 'project-1';

/// The token of the shared project.
const _token = 'token-1';

/// The enrolment secret of the relays.
const _secret = 'secret';

/// The id of the deleted person.
const ocptHistoryPersonId = 'ada';

/// The first name of the deleted person.
const ocptHistoryName = 'Zorgblattine';

/// The phone number of the deleted person.
const ocptHistoryPhone = '+33699887766';

/// The name of the deleted person's file.
const ocptHistoryFileName = 'zorgblattine-release.pdf';

/// Everything that must not stay once the person is deleted.
const ocptHistorySecrets = [ocptHistoryName, ocptHistoryPhone, ocptHistoryFileName];

/// The services every device of a test shares.
class OcptHistoryEnvironment {
  /// The settings of the machine.
  final OcptPropertiesManager properties;

  /// The pairing service.
  final OcptPairingService pairingService;

  /// The directory the files of a test are written in, renewed by [open].
  late Directory directory;

  /// The overrides in place before [open].
  HttpOverrides? _previousOverrides;

  /// Class constructor
  OcptHistoryEnvironment._(this.properties, this.pairingService);

  /// Serve a new relay over a database file of its own, its handler wrapped by [wrap].
  Future<OcptHistoryRelay> relay(
    String name, {
    shelf.Handler Function(shelf.Handler handler)? wrap,
  }) async {
    final folder = Directory(p.join(directory.path, 'relay-$name'))..createSync();
    final store = OcptRelayStore(p.join(folder.path, 'relay.db'));
    final handler = OcptRelayServer(store: store, enrolmentSecret: _secret).handler;
    final server = await shelf_io.serve(wrap?.call(handler) ?? handler, 'localhost', 0);

    return OcptHistoryRelay._(folder, store, server);
  }

  /// Make a directory for one test and let its requests through.
  void open() {
    // `flutter test` installs a global HttpOverrides that fails every real request.
    _previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    directory = Directory.systemTemp.createTempSync('ocpt_history_');
  }

  /// Get the first device of the project, holding the project and nothing else, paired with
  /// [relay].
  Future<OcptHistoryDevice> firstDevice(OcptHistoryRelay relay) async {
    final seed = await OcptSyncReplica.first('device-seed');
    await seed.insertProjectInfo();
    final path = p.join(directory.path, 'a.ocpt');
    final replica = await seed.copyTo('device-a', File(path));
    await seed.close();
    await pairingService.savePairing(
      database: replica.database,
      projectId: ocptHistoryProjectId,
      relayBaseUri: relay.baseUri,
      token: _token,
    );

    return OcptHistoryDevice(this, replica, path);
  }

  /// Set up the services, with a secure storage held in memory.
  static Future<OcptHistoryEnvironment> start() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final properties = OcptPropertiesManager();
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

    return OcptHistoryEnvironment._(
      properties,
      OcptPairingService(logger: const SilentLogger(), secretsManager: secretsManager),
    );
  }

  /// Delete the directory of the test.
  void close() {
    directory.deleteSync(recursive: true);
    HttpOverrides.global = _previousOverrides;
  }
}

/// One relay served in-process over a real socket, on a database file.
class OcptHistoryRelay {
  /// The folder of the relay's database files.
  final Directory folder;

  /// The storage of the relay.
  final OcptRelayStore store;

  /// The socket the relay is served on.
  final HttpServer server;

  /// Get the address of the relay.
  Uri get baseUri => Uri.parse('http://localhost:${server.port}');

  /// Get the project's history mark.
  String? get mark => store.historyMark(ocptHistoryProjectId);

  /// Get the descriptor of the held copy, or null.
  OcptSnapshotDescriptor? get copy => store.fetchLatestSnapshot(ocptHistoryProjectId)?.$1;

  /// Class constructor
  OcptHistoryRelay._(this.folder, this.store, this.server);

  /// Open a transport to the shared project on this relay.
  OcptRelayRemoteStorage open() => OcptRelayRemoteStorage(
    logger: const SilentLogger(),
    relayBaseUri: baseUri,
    projectId: ocptHistoryProjectId,
    token: _token,
    enrolmentSecret: _secret,
  );

  /// Get the secrets found anywhere the relay keeps something: in its database files as written
  /// and once their base 64 runs are decoded (the changesets are kept that way), and inside the
  /// copy it holds, which is a compressed package.
  Set<String> found([List<String> secrets = ocptHistorySecrets]) {
    final haystacks = <String>[];
    for (final file in folder.listSync().whereType<File>()) {
      final text = latin1.decode(file.readAsBytesSync());
      haystacks.add(text);
      for (final run in RegExp('[A-Za-z0-9+/]{16,}={0,2}').allMatches(text)) {
        final encoded = run.group(0)!;
        // A run may start with a byte of the record around it: every alignment is tried.
        for (var shift = 0; shift < 4; shift++) {
          final part = encoded.substring(shift).replaceAll('=', '');
          final whole = part.substring(0, part.length - part.length % 4);
          haystacks.add(latin1.decode(base64Decode(whole)));
        }
      }
    }
    for (final changeset in store.readSince(ocptHistoryProjectId, OcptSequenceNumber.zero)) {
      haystacks.add(latin1.decode(changeset.envelope.payload));
    }
    final held = store.fetchLatestSnapshot(ocptHistoryProjectId);
    if (held != null) {
      for (final entry in ZipDecoder().decodeBytes(held.$2).files) {
        haystacks
          ..add(entry.name)
          ..add(latin1.decode(entry.readBytes() ?? Uint8List(0)));
      }
    }

    return {
      for (final secret in secrets)
        if (haystacks.any((text) => text.contains(secret))) secret,
    };
  }

  /// Close the server and its storage.
  Future<void> stop() async {
    await server.close(force: true);
    store.close();
  }
}

/// One device of the shared project: its replica and its own sync manager.
class OcptHistoryDevice {
  /// The services shared by the devices.
  final OcptHistoryEnvironment environment;

  /// The replica of the project.
  final OcptSyncReplica replica;

  /// The path of the replica's project file.
  final String path;

  /// The manager of the device.
  final OcptSyncManager manager;

  /// Get the project file of the replica.
  OcptProjectDatabase get database => replica.database;

  /// Class constructor
  OcptHistoryDevice(this.environment, this.replica, this.path)
    : manager = OcptSyncManager(
        propertiesManager: environment.properties,
        pairingService: environment.pairingService,
        changesetService: replica.changesetService,
      );

  /// Copy this replica's file as another device's, as it stands.
  Future<OcptHistoryDevice> copy(String name) async {
    final copyPath = p.join(environment.directory.path, '$name.ocpt');
    final copied = await replica.copyTo('device-$name', File(copyPath));

    return OcptHistoryDevice(environment, copied, copyPath);
  }

  /// Start a session against [relay] over [storage], and wait for its first run and the cleaning
  /// that follows it. The session is left running. The default transport announces nothing, so
  /// that no events socket is opened.
  Future<void> start(
    OcptHistoryRelay relay, {
    OcptRemoteStorage? storage,
    Duration historyRetryDelay = Duration.zero,
    String? projectFilePath,
  }) async {
    await open(
      relay,
      storage: storage,
      historyRetryDelay: historyRetryDelay,
      projectFilePath: projectFilePath,
    );
    await manager.syncSession!.historyPassSettled;
  }

  /// Start a session as [start] does, without waiting for the cleaning.
  Future<void> open(
    OcptHistoryRelay relay, {
    OcptRemoteStorage? storage,
    Duration historyRetryDelay = Duration.zero,
    String? projectFilePath,
  }) async {
    await manager.startSyncSession(
      projectId: ocptHistoryProjectId,
      database: database,
      deviceId: replica.deviceId,
      relayId: relay.baseUri.toString(),
      storage: storage ?? OcptHistoryProbeStorage(relay.open()),
      projectFilePath: projectFilePath ?? path,
      pushInterval: const Duration(hours: 1),
    );
    manager.syncSession!.historyRetryDelay = historyRetryDelay;
  }

  /// Sync once more with the running session, and wait for the cleaning that follows.
  Future<void> again() async {
    await manager.syncNow();
    await manager.syncSession!.historyPassSettled;
  }

  /// Open the project against [relay], sync, and close it.
  Future<void> sync(OcptHistoryRelay relay, {OcptRemoteStorage? storage}) async {
    await start(relay, storage: storage);
    await manager.stopSyncSession();
  }

  /// Write the person the tests delete, with their phone number and their file.
  Future<void> addPerson() async {
    await replica.insertRow(
      database.ocptPeopleTable,
      ocptHistoryPersonId,
      OcptPeopleTableCompanion.insert(
        id: ocptHistoryPersonId,
        firstName: const Value(ocptHistoryName),
        phone: const Value(ocptHistoryPhone),
      ),
    );
    await replica.insertRow(
      database.ocptAssetsTable,
      'release',
      OcptAssetsTableCompanion.insert(
        id: 'release',
        kind: OcptAssetKind.document,
        path: '/nowhere/$ocptHistoryFileName',
        label: const Value(ocptHistoryFileName),
        addedAt: DateTime.utc(2026),
        personId: const Value(ocptHistoryPersonId),
      ),
    );
  }

  /// Delete the person [personId], as the app does.
  Future<void> deletePerson([String personId = ocptHistoryPersonId]) async {
    Future<String> deviceId() async => replica.deviceId;

    final service = OcptPeopleService(
      logger: const SilentLogger(),
      deviceId: deviceId,
      assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: deviceId),
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: deviceId,
      ),
      joinedProjects: () async => const OcptJoinedProjects([]),
    );
    await service.deletePerson(database: database, personId: personId).okOrFail;
  }

  /// Get the people of the replica, by id: their first name, phone and tombstone.
  Future<Map<String, (String, String, bool)>> people() async => {
    for (final row in await database.select(database.ocptPeopleTable).get())
      row.id: (row.firstName, row.phone, row.isDeleted),
  };

  /// Close the manager's session and the replica.
  Future<void> close() async {
    await manager.stopSyncSession();
    await replica.close();
  }
}

/// Get the replica of [deviceId] over the project file at [path].
OcptSyncReplica ocptReplicaOf(String deviceId, String path) =>
    OcptSyncReplica(deviceId, OcptProjectDatabase.alongsideAnother(File(path)));

/// A transport to a relay whose history calls can be made to fail or to hang, and which counts
/// them.
class OcptHistoryProbeStorage implements OcptRemoteStorage {
  /// The transport the calls go to.
  final OcptRelayRemoteStorage inner;

  /// The names of the calls that answer unreachable instead of going through.
  final Set<String> failing;

  /// The names of the calls the relay refuses instead of answering.
  final Set<String> refusing;

  /// The names of the calls that raise instead of answering.
  final Set<String> throwing;

  /// The names of the calls that answer that what they replace was replaced already.
  final Set<String> outdating;

  /// The calls made, by name.
  final List<String> calls;

  /// What the calls of a name wait for before they go through.
  final Map<String, Completer<void>> gates;

  /// Announce nothing.
  @override
  Stream<void> get newWorkStream => const Stream.empty();

  /// Emit nothing.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Class constructor
  OcptHistoryProbeStorage(this.inner)
    : failing = <String>{},
      refusing = <String>{},
      throwing = <String>{},
      outdating = <String>{},
      calls = <String>[],
      gates = <String, Completer<void>>{};

  /// Count the calls named [name].
  int count(String name) => calls.where((call) => call == name).length;

  /// Drop the payload.
  @override
  void sendPresence(String opaquePayload) {}

  /// Append through [inner].
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) => inner.append(envelope);

  /// Note the read, and answer it unless it is made to fail.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async {
    final name = cursor == OcptSequenceNumber.zero ? 'readAll' : 'readSince';
    calls.add(name);
    if (throwing.contains(name)) {
      // What it says must reach no log.
      throw StateError(ocptHistoryPhone);
    }
    return failing.contains(name)
        ? const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable)
        : inner.readSince(cursor);
  }

  /// Note the upload, and do it unless it is made to fail.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) async {
    calls.add('upload');
    await gates['upload']?.future;
    return failing.contains('upload')
        ? const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unreachable)
        : inner.uploadSnapshot(descriptor, bytes);
  }

  /// Note the fetch, and answer it unless it is made to fail.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() async {
    calls.add('fetch');
    return failing.contains('fetch')
        ? const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable)
        : inner.fetchLatestSnapshot();
  }

  /// Note the replacement, wait for its gate, and do it unless it is made to fail.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) async {
    calls.add('replace');
    await gates['replace']?.future;
    if (throwing.remove('replaceOnce')) {
      throw StateError(ocptHistoryPhone);
    }
    if (outdating.contains('replace')) {
      return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.outdated);
    }
    if (refusing.contains('replace')) {
      return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.rejected);
    }
    return failing.contains('replace')
        ? const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unreachable)
        : inner.replaceChangeset(changeset, replacedDigest: replacedDigest);
  }

  /// Note the read of the mark, and answer it unless it is made to fail.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() async {
    calls.add('readMark');
    return failing.contains('readMark')
        ? const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable)
        : inner.readHistoryMark();
  }

  /// Note the write of the mark, and do it unless it is made to fail.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) async {
    final name = mark == null ? 'clearMark' : 'writeMark';
    calls.add(name);
    await gates[name]?.future;
    if (refusing.contains(name)) {
      return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.rejected);
    }
    return failing.contains(name)
        ? const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unreachable)
        : inner.writeHistoryMark(mark);
  }

  /// Put the blob through [inner].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) =>
      inner.putBlob(blobId, bytes);

  /// Get the blob through [inner].
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) =>
      inner.getBlob(blobId);

  /// Ask [inner] for the blob.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) => inner.hasBlob(blobId);

  /// List the blobs of [inner].
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() => inner.listBlobs();

  /// Delete the blob through [inner].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) => inner.deleteBlob(blobId);
}
