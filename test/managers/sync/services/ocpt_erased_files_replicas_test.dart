// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import '../../../ocpt_result_expectations.dart';
import '../../../owned_file_test_doubles.dart';
import 'ocpt_asset_transfer_test_doubles.dart' show eventually;
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// One device of the scenarios: its replica in its own folder, and its transfers over the relay.
class _Device {
  /// The replica.
  final OcptSyncReplica replica;

  /// The folder of the project file.
  final Directory directory;

  /// The transport to the relay.
  final OcptRelayRemoteStorage storage;

  /// The transfers, running while the device is online.
  late OcptAssetTransferService transfers;

  /// The path of the project file.
  String get projectFilePath => '${directory.path}/movie.ocpt';

  /// The service writing the people and their files.
  OcptPeopleService get people {
    Future<String> deviceId() async => replica.deviceId;

    return OcptPeopleService(
      logger: const SilentLogger(),
      deviceId: deviceId,
      assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: deviceId),
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: deviceId,
      ),
      joinedProjects: _noneJoined,
    );
  }

  /// Class constructor
  _Device(this.replica, this.directory, this.storage);

  /// Give the person their photo, and send its files.
  Future<String> addPhoto(String name) async {
    final id = await people
        .setPersonPhoto(
          database: replica.database,
          personId: 'ada',
          projectFilePath: projectFilePath,
          image: testOwnedImage(name),
          label: name,
        )
        .valueOrFail;
    await transfers.noteAssetAdded(id);

    return id;
  }

  /// Push and pull the changesets, then let the transfers catch up, as a connection that is back
  /// does.
  Future<void> connect() async {
    await replica.sync(storage);
    await transfers.catchUp();
  }

  /// Start the transfers.
  void startTransfers() {
    transfers = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: replica.database,
      projectFilePath: projectFilePath,
      storage: storage,
      pushChangesets: () => replica.sync(storage),
      retryDelays: const [],
      pingListingInterval: const Duration(milliseconds: 10),
    )..start();
  }

  /// Get the files under the project's `assets` folder.
  List<String> files() {
    final assets = Directory('${directory.path}/assets');

    return assets.existsSync()
        ? [for (final entry in assets.listSync(recursive: true)) entry.path]
        : const [];
  }
}

/// Run the tests of the files of a person erased while two devices share the project.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory directory;
  late OcptRelayStore store;
  late HttpServer server;
  late HttpOverrides? previousOverrides;
  late _Device a;
  late _Device b;

  OcptRelayRemoteStorage relay() => OcptRelayRemoteStorage(
    logger: const SilentLogger(),
    relayBaseUri: Uri.parse('http://localhost:${server.port}'),
    projectId: 'project-1',
    token: 'token-1',
    enrolmentSecret: 'secret',
  );

  Future<List<String>> onRelay() async => (await a.storage.listBlobs()).value!;

  setUp(() async {
    // `flutter test` installs a global HttpOverrides that fails every real request.
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    directory = await Directory.systemTemp.createTemp('ocpt_erased_replicas_');
    store = OcptRelayStore(':memory:');
    server = await shelf_io.serve(
      OcptRelayServer(store: store, enrolmentSecret: 'secret').handler,
      'localhost',
      0,
    );

    final first = await OcptSyncReplica.first('device-a');
    await first.insertProjectInfo();
    await first.insertRow(
      first.database.ocptPeopleTable,
      'ada',
      OcptPeopleTableCompanion.insert(id: 'ada', firstName: const Value('Ada')),
    );
    a = _Device(first, Directory('${directory.path}/a')..createSync(), relay());
    // The relay knows the project from its first changeset, which its events need.
    await first.sync(a.storage);
    a.startTransfers();

    final bDirectory = Directory('${directory.path}/b')..createSync();
    b = _Device(
      await first.copyTo('device-b', File('${bDirectory.path}/movie.ocpt')),
      bDirectory,
      relay(),
    );
    await b.replica.sync(b.storage);
    b.startTransfers();
  });

  tearDown(() async {
    for (final device in [a, b]) {
      await device.transfers.stop();
      device.storage.dispose();
      await device.replica.close();
    }
    await server.close(force: true);
    store.close();
    await directory.delete(recursive: true);
    HttpOverrides.global = previousOverrides;
  });

  Future<void> erase() async {
    await a.people.deletePerson(database: a.replica.database, personId: 'ada').okOrFail;
  }

  Future<void> expectNothingAnywhere() async {
    expect(a.files(), isEmpty);
    expect(b.files(), isEmpty);
    expect(await onRelay(), isEmpty);
  }

  test('a device offline with the file when the person is erased ends with none', () async {
    await a.addPhoto('ada');
    await b.connect();
    await eventually(() => b.files().isNotEmpty);
    await b.transfers.stop();

    await erase();
    await a.connect();
    expect(await onRelay(), isEmpty);

    // Back: its transfers may send the file again before the erasure is pulled.
    b.startTransfers();
    await b.transfers.catchUp();
    expect(await onRelay(), isNotEmpty);
    await b.connect();
    await a.connect();

    await eventually(() => a.files().isEmpty && b.files().isEmpty);
    await expectNothingAnywhere();
  });

  test('a file added by a device that had not heard of the erasure goes too', () async {
    await a.addPhoto('ada');
    await b.connect();
    await b.transfers.stop();

    await erase();
    // B, away, gives the person another photo and sends its files before pulling anything.
    b.transfers = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: b.replica.database,
      projectFilePath: b.projectFilePath,
      storage: b.storage,
      retryDelays: const [],
    )..start();
    await b.addPhoto('another');
    await a.connect();

    await b.connect();
    await a.connect();
    await b.connect();

    await eventually(() => a.files().isEmpty && b.files().isEmpty);
    await expectNothingAnywhere();
  });
}
