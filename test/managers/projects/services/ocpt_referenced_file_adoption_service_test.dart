// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';
import 'package:path/path.dart' as p;

import '../../../file_access_test_doubles.dart';
import '../../../on_set_photo_test_doubles.dart';
import '../../sync/services/ocpt_field_conflict_test_doubles.dart';
import '../../sync/services/ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// The device every write of these tests is stamped as.
const _deviceId = 'device-a';

/// An encoder counting what it was asked to encode, and holding it back until a test lets it go.
class _CountingEncoder extends FakeOwnedImageEncoder {
  /// The specs asked, in order.
  final List<OcptOwnedImageSpec> asked = [];

  /// Completed when the first picture reaches the encoder.
  final Completer<void> reached = Completer<void>();

  /// Class constructor
  _CountingEncoder({super.gate});

  /// Remember [spec], then encode as the fake does.
  @override
  Future<OcptEncodedImage?> encode(
    Uint8List source, {
    required bool alreadyReduced,
    required OcptOwnedImageSpec spec,
  }) {
    asked.add(spec);
    if (!reached.isCompleted) {
      reached.complete();
    }

    return super.encode(source, alreadyReduced: alreadyReduced, spec: spec);
  }
}

/// A store doing something of a test's right after it wrote a picture.
class _HookedStore extends OcptOwnedImageStore {
  /// What is done once the files are written.
  final Future<void> Function(String imagePath) afterWrite;

  /// Class constructor
  const _HookedStore({required this.afterWrite});

  /// Write as the real store does, then do what the test asked.
  @override
  Future<void> write({
    required String projectFilePath,
    required String imagePath,
    required OcptEncodedImage image,
  }) async {
    await super.write(projectFilePath: projectFilePath, imagePath: imagePath, image: image);
    await afterWrite(imagePath);
  }
}

/// Run the tests of [OcptReferencedFileAdoptionService].
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late String projectFilePath;
  late OcptSyncReplica replica;
  late _CountingEncoder encoder;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_image_adoption_');
    projectFilePath = p.join(tempDir.path, 'movie.ocpt');
    replica = await OcptSyncReplica.first(_deviceId);
    encoder = _CountingEncoder();
  });

  tearDown(() async {
    await replica.close();
    await tempDir.delete(recursive: true);
  });

  OcptReferencedFileAdoptionService buildService([
    OcptOwnedImageEncoder? other,
    FakeLogger? logger,
  ]) => OcptReferencedFileAdoptionService(
    logger: logger ?? const SilentLogger(),
    deviceId: () async => _deviceId,
    encoder: other ?? encoder,
    joinedProjects: _noneJoined,
  );

  /// Write a picture the user owns, and answer its absolute path.
  String original(String name, {int width = 64}) {
    final file = File(p.join(tempDir.path, 'originals', name));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(testJpegBytes(width: width));

    return file.path;
  }

  Future<void> insertAsset(
    String id,
    String path, {
    OcptAssetKind kind = OcptAssetKind.storyboardPanelImage,
    String label = '',
    bool isDeleted = false,
  }) => replica.insertRow(
    replica.database.ocptAssetsTable,
    id,
    OcptAssetsTableCompanion.insert(
      id: id,
      kind: kind,
      path: path,
      label: Value(label),
      addedAt: DateTime.utc(2026, 3),
      sortKey: const Value('m'),
      isDeleted: Value(isDeleted),
    ),
  );

  Future<OcptAssetRow> asset(String id) => (replica.database.select(
    replica.database.ocptAssetsTable,
  )..where((table) => table.id.equals(id))).getSingle();

  Future<List<String>> adopt(
    OcptReferencedFileAdoptionService service, {
    bool Function()? isStillOpen,
    void Function(String)? onAdopted,
  }) async {
    final result = await service.adopt(
      database: replica.database,
      projectFilePath: projectFilePath,
      isStillOpen: isStillOpen,
      onAdopted: onAdopted,
    );
    expect(result.status, OcptDatabaseStatus.ok);

    return result.value!;
  }

  File ownedFile(String path) => File(ocptAssetLocalPathOf(projectFilePath, path));

  test('a row whose id climbs out of the assets folder is left alone', () async {
    projectFilePath = p.join(tempDir.path, 'a', 'b', 'movie.ocpt');
    Directory(p.join(tempDir.path, 'a', 'b', 'assets')).createSync(recursive: true);
    final path = original('panel.jpg');
    await insertAsset('../../../out', path);
    await insertAsset('z-good', path);

    final ids = await adopt(buildService());

    expect(ids, ['z-good']);
    expect(Directory(p.join(tempDir.path, 'out')).existsSync(), isFalse);
    expect((await asset('../../../out')).path, path);
  });

  test('a panel image and an underlay are copied into the rows that named them', () async {
    final panel = original('panel 1.jpg');
    final plan = original('plan.jpg', width: 80);
    await insertAsset('a-panel', panel);
    await insertAsset('b-plan', plan, kind: OcptAssetKind.floorPlanUnderlay, label: 'Ground floor');
    final announced = <String>[];

    final ids = await adopt(buildService(), onAdopted: announced.add);

    expect(ids, ['a-panel', 'b-plan']);
    expect(announced, ids);
    expect(encoder.asked, [
      OcptOwnedImageSpec.storyboardPanelImage,
      OcptOwnedImageSpec.floorPlanUnderlay,
    ]);
    for (final id in ids) {
      final row = await asset(id);
      expect(ocptIsOwnedAssetPath(row.path), isTrue);
      expect(row.path, ocptOwnedImageRelativePath(assetId: id, contentDigest: row.contentDigest!));
      expect(ownedFile(row.path).lengthSync(), row.byteLength);
      expect(ownedFile(ocptOwnedImageThumbnailPathOf(row.path)).existsSync(), isTrue);
      expect(row.thumbnailDigest, isNotNull);
      expect(row.sortKey, 'm');
      expect(row.addedAt.isAtSameMomentAs(DateTime.utc(2026, 3)), isTrue);
      expect(row.isDeleted, isFalse);
    }
    expect((await asset('a-panel')).label, 'panel 1.jpg');
    expect((await asset('a-panel')).kind, OcptAssetKind.storyboardPanelImage);
    expect((await asset('b-plan')).label, 'Ground floor');
    expect(File(panel).existsSync(), isTrue, reason: 'the original is never touched');
  });

  test('the columns of a copy are stamped with one tick, marked as no edit', () async {
    await insertAsset('a-panel', original('panel.jpg'));

    await adopt(buildService());

    final stamps =
        await (replica.database.select(replica.database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.rowId.equals('a-panel') &
                  table.columnName.isIn([
                    'path',
                    'label',
                    'contentDigest',
                    'thumbnailDigest',
                    'byteLength',
                  ]),
            ))
            .get();
    expect(stamps, hasLength(5));
    final versions = {for (final stamp in stamps) stamp.version};
    expect(versions, hasLength(1));
    final ticks = await replica.database.select(replica.database.ocptSyncQuietTicksTable).get();
    expect(
      [
        for (final tick in ticks)
          if (tick.version == versions.single && tick.deviceId == _deviceId) tick.kind,
      ],
      [OcptQuietTickKind.engine.name],
    );
  });

  test('a second run finds nothing to do', () async {
    await insertAsset('a-panel', original('panel.jpg'));
    final service = buildService();
    await adopt(service);
    final before = await asset('a-panel');

    expect(await adopt(service), isEmpty);
    expect(await asset('a-panel'), before);
    expect(encoder.asked, hasLength(1));
  });

  /// Write a document the user owns, and answer its absolute path.
  String originalDocument(String name, {List<int>? bytes}) {
    final file = File(p.join(tempDir.path, 'originals', name));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes ?? utf8.encode('document $name'));

    return file.path;
  }

  test('the photos of the resources are reduced with a thumbnail', () async {
    const kinds = [
      OcptAssetKind.personPhoto,
      OcptAssetKind.locationPhoto,
      OcptAssetKind.elementPhoto,
    ];
    final photo = original('face.jpg', width: 3000);
    for (final kind in kinds) {
      await insertAsset('asset-${kind.name}', photo, kind: kind);
    }

    expect(await adopt(buildService()), hasLength(kinds.length));
    expect(encoder.asked, List.filled(kinds.length, OcptOwnedImageSpec.resourcePhoto));
    for (final kind in kinds) {
      final row = await asset('asset-${kind.name}');
      expect(ocptIsOwnedAssetPath(row.path), isTrue, reason: kind.name);
      expect(row.label, 'face.jpg');
      expect(row.thumbnailDigest, isNotNull);
      expect(ownedFile(row.path).existsSync(), isTrue);
      expect(ownedFile(ocptOwnedImageThumbnailPathOf(row.path)).existsSync(), isTrue);
    }
    expect(File(photo).existsSync(), isTrue);
  });

  test('documents and receipts are copied as they are, without a thumbnail', () async {
    final permit = originalDocument('permit.PDF');
    final receipt = originalDocument('receipt.jpg');
    await insertAsset('a-document', permit, kind: OcptAssetKind.document, label: 'Permit');
    await insertAsset('b-receipt', receipt, kind: OcptAssetKind.receipt);

    expect(await adopt(buildService()), ['a-document', 'b-receipt']);

    final document = await asset('a-document');
    expect(document.path, startsWith('assets/a-document/'));
    expect(document.path, endsWith('.pdf'));
    expect(document.label, 'Permit');
    expect(document.thumbnailDigest, isNull);
    expect(document.byteLength, File(permit).lengthSync());
    expect(ownedFile(document.path).readAsBytesSync(), File(permit).readAsBytesSync());
    expect((await asset('b-receipt')).label, 'receipt.jpg');
    expect(encoder.asked, isEmpty);
  });

  test('a document too big, of another type or unreadable stays an address', () async {
    final logger = FakeLogger();
    final big = originalDocument('big.pdf', bytes: Uint8List(ocptOwnedDocumentMaxBytes + 1));
    await insertAsset('a-big', big, kind: OcptAssetKind.document);
    await insertAsset('b-type', originalDocument('run.exe'), kind: OcptAssetKind.receipt);
    final folder = Directory(p.join(tempDir.path, 'originals', 'folder.pdf'))
      ..createSync(recursive: true);
    await insertAsset('c-folder', folder.path, kind: OcptAssetKind.document);
    await insertAsset('d-photo', originalDocument('face.exe'), kind: OcptAssetKind.personPhoto);
    final before = await replica.database.select(replica.database.ocptAssetsTable).get();

    expect(await adopt(buildService(null, logger)), isEmpty);

    expect(await replica.database.select(replica.database.ocptAssetsTable).get(), before);
    expect(Directory(p.join(tempDir.path, 'assets')).existsSync(), isFalse);
    for (final record in logger.recordsAtLevel(LogsLevel.warn)) {
      expect(record.message.toString(), isNot(contains(tempDir.path)));
    }
  });

  test('a file that was not there at one opening is copied at the next', () async {
    final path = p.join(tempDir.path, 'originals', 'late.pdf');
    await insertAsset('a-late', path, kind: OcptAssetKind.document);

    expect(await adopt(buildService()), isEmpty);
    originalDocument('late.pdf');

    expect(await adopt(buildService()), ['a-late']);
  });

  test('what decides which files may be read is loaded once a run', () async {
    for (final id in ['a1', 'a2', 'a3']) {
      await insertAsset(
        id,
        p.join(tempDir.path, 'originals', '$id.pdf'),
        kind: OcptAssetKind.document,
      );
    }
    var loads = 0;
    final service = OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async {
        loads++;
        return _deviceId;
      },
      encoder: encoder,
      joinedProjects: _noneJoined,
    );

    expect(await adopt(service), isEmpty);

    expect(loads, 1);
  });

  test('an on-set photo is never touched', () async {
    final photo = original('face.jpg');
    await insertAsset('a-photo', photo, kind: OcptAssetKind.onSetPhoto);

    expect(await adopt(buildService()), isEmpty);
    expect((await asset('a-photo')).path, photo);
  });

  test('the files written for a row that changed meanwhile are taken back', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final other = original('two.jpg');
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final running = adopt(buildService());
    await encoder.reached.future;
    await replica.setColumns('assets', 'a-panel', {'path': other});
    gate.complete();

    expect(await running, isEmpty);
    expect((await asset('a-panel')).path, other);
    expect(Directory(p.join(tempDir.path, 'assets', 'a-panel')).existsSync(), isFalse);
  });

  test('a file already beside the project is not taken back with the others', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final folder = Directory(p.join(tempDir.path, 'assets', 'a-panel'))
      ..createSync(recursive: true);
    final kept = File(p.join(folder.path, 'kept.txt'))..writeAsStringSync('kept');
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final running = adopt(buildService());
    await encoder.reached.future;
    await replica.setColumns('assets', 'a-panel', {'is_deleted': 1});
    gate.complete();

    expect(await running, isEmpty);
    expect(folder.listSync().map((entry) => entry.path), [kept.path]);
  });

  test('a file the row names is left when the project closed once it was written', () async {
    await insertAsset('a-panel', original('one.jpg'));
    var isOpen = true;
    late String written;
    final service = OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async => _deviceId,
      encoder: encoder,
      // Another device's copy of the same picture is merged, then the project is closed.
      store: _HookedStore(
        afterWrite: (path) async {
          written = path;
          await replica.setColumns('assets', 'a-panel', {'path': path});
          isOpen = false;
        },
      ),
      joinedProjects: _noneJoined,
    );

    expect(await adopt(service, isStillOpen: () => isOpen), isEmpty);

    expect(ownedFile(written).existsSync(), isTrue);
    expect(ownedFile(ocptOwnedImageThumbnailPathOf(written)).existsSync(), isTrue);
  });

  test('a file is left when the database can no longer say whether a row names it', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final database = OcptProjectDatabase.alongsideAnother(File(p.join(tempDir.path, 'c.ocpt')));
    await database.into(database.ocptAssetsTable).insert(await asset('a-panel'));
    late String written;
    final service = OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async => _deviceId,
      encoder: encoder,
      store: _HookedStore(
        afterWrite: (path) async {
          written = path;
          await database.close();
        },
      ),
      joinedProjects: _noneJoined,
    );

    final run = await service.adopt(database: database, projectFilePath: projectFilePath);

    expect(run.status, OcptDatabaseStatus.databaseError);
    expect(ownedFile(written).existsSync(), isTrue);
  });

  test('a file the row names is left when the copy beside it is damaged', () async {
    final source = original('one.jpg');
    await insertAsset('a-panel', source);
    final image = (await FakeOwnedImageEncoder().encode(
      File(source).readAsBytesSync(),
      alreadyReduced: false,
      spec: OcptOwnedImageSpec.storyboardPanelImage,
    ))!;
    final target = ocptOwnedImageRelativePath(
      assetId: 'a-panel',
      contentDigest: image.contentDigest,
    );
    ownedFile(ocptOwnedImageThumbnailPathOf(target))
      ..createSync(recursive: true)
      ..writeAsStringSync('half');
    final service = OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async => _deviceId,
      encoder: encoder,
      // Another device's copy of the same picture is merged while this one writes it.
      store: _HookedStore(
        afterWrite: (path) => replica.setColumns('assets', 'a-panel', {'path': path}),
      ),
      joinedProjects: _noneJoined,
    );

    expect(await adopt(service), isEmpty);

    expect(ownedFile(target).existsSync(), isTrue);
  });

  test('a file already where the copy is written is left with a row that changed', () async {
    final path = original('one.jpg');
    await insertAsset('a-panel', path);
    final image = (await FakeOwnedImageEncoder().encode(
      File(path).readAsBytesSync(),
      alreadyReduced: false,
      spec: OcptOwnedImageSpec.storyboardPanelImage,
    ))!;
    final target = ocptOwnedImageRelativePath(
      assetId: 'a-panel',
      contentDigest: image.contentDigest,
    );
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final running = adopt(buildService());
    await encoder.reached.future;
    // The same files arrive from another device while this one reduces the picture.
    ownedFile(target).createSync(recursive: true);
    ownedFile(target).writeAsBytesSync(image.imageBytes);
    ownedFile(ocptOwnedImageThumbnailPathOf(target)).writeAsBytesSync(image.thumbnailBytes);
    await replica.setColumns('assets', 'a-panel', {'path': original('two.jpg')});
    gate.complete();

    expect(await running, isEmpty);
    expect(ownedFile(target).existsSync(), isTrue);
    expect(ownedFile(ocptOwnedImageThumbnailPathOf(target)).existsSync(), isTrue);
  });

  test('an address another device wrote is never asked of the disk', () async {
    await replica.database
        .into(replica.database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
        );
    projectFilePath = p.join(tempDir.path, 'project', 'movie.ocpt');
    Directory(p.dirname(projectFilePath)).createSync();
    await insertAsset('a-outside', original('outside.pdf'), kind: OcptAssetKind.document);
    await insertAsset('b-server', r'\\serveur\partage\secret.pdf', kind: OcptAssetKind.document);
    await replica.database.customStatement(
      "UPDATE row_field_versions SET device_id = 'device-b' WHERE column_name = 'path'",
    );

    late List<String> adopted;
    final asked = await recordFileAccess(() async => adopted = await adopt(buildService()));

    expect(adopted, isEmpty);
    expect(asked.where((path) => path.contains('outside.pdf')), isEmpty);
    expect(asked.where((path) => path.contains('secret.pdf')), isEmpty);
  });

  test('a removed image, an absent original and an empty path leave the row as it is', () async {
    await insertAsset('a-removed', original('removed.jpg'), isDeleted: true);
    await insertAsset('b-absent', p.join(tempDir.path, 'originals', 'gone.jpg'));
    await insertAsset('c-windows', r'C:\boards\gone.jpg');
    await insertAsset('d-empty', '');
    final before = await replica.database.select(replica.database.ocptAssetsTable).get();

    expect(await adopt(buildService()), isEmpty);
    expect(await replica.database.select(replica.database.ocptAssetsTable).get(), before);
  });

  test('an unreadable file or a folder that refuses a write leaves the others copied', () async {
    final broken = File(p.join(tempDir.path, 'broken.jpg'))..writeAsStringSync('not a picture');
    await insertAsset('a-broken', broken.path);
    // A folder given as the original cannot be read.
    final folder = Directory(p.join(tempDir.path, 'folder.jpg'))..createSync();
    await insertAsset('b-folder', folder.path);
    await insertAsset('c-refused', original('refused.jpg'));
    // A file where the folder of the asset goes: nothing can be written under it.
    Directory(p.join(tempDir.path, 'assets')).createSync();
    File(p.join(tempDir.path, 'assets', 'c-refused')).writeAsStringSync('');
    await insertAsset('d-fine', original('fine.jpg'));

    expect(await adopt(buildService()), ['d-fine']);
    for (final id in ['a-broken', 'b-folder', 'c-refused']) {
      expect((await asset(id)).contentDigest, isNull, reason: id);
    }
  });

  test('files already beside the project are taken back without the original', () async {
    final path = original('panel.jpg');
    await insertAsset('a-panel', path);
    await adopt(buildService());
    final copied = await asset('a-panel');
    await replica.setColumns('assets', 'a-panel', {
      'path': path,
      'content_digest': null,
      'thumbnail_digest': null,
      'byte_length': null,
    });
    File(path).deleteSync();

    expect(await adopt(buildService()), ['a-panel']);
    final row = await asset('a-panel');
    expect(row.path, copied.path);
    expect(row.contentDigest, copied.contentDigest);
    expect(row.thumbnailDigest, copied.thumbnailDigest);
    expect(row.byteLength, copied.byteLength);
    expect(encoder.asked, hasLength(1));
  });

  test('a damaged file beside the project is not taken back', () async {
    await insertAsset('a-panel', p.join(tempDir.path, 'gone.jpg'));
    final folder = Directory(p.join(tempDir.path, 'assets', 'a-panel'))
      ..createSync(recursive: true);
    File(p.join(folder.path, '0123456789abcdef.jpg')).writeAsStringSync('half');
    File(p.join(folder.path, '0123456789abcdef.thumb.jpg')).writeAsStringSync('half');

    expect(await adopt(buildService()), isEmpty);
    expect((await asset('a-panel')).contentDigest, isNull);
  });

  test('a previewed version is never written', () async {
    await insertAsset('a-panel', original('panel.jpg'));
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);
    await preview
        .into(preview.ocptAssetsTable)
        .insert(await asset('a-panel'), mode: InsertMode.insert);

    final result = await buildService().adopt(database: preview, projectFilePath: projectFilePath);

    expect(result.status, OcptDatabaseStatus.ok);
    expect(result.value ?? const <String>[], isEmpty);
    expect(encoder.asked, isEmpty);
    expect(Directory(p.join(tempDir.path, 'assets')).existsSync(), isFalse);
  });

  test('a run stops as soon as the project is closed', () async {
    await insertAsset('a-panel', original('one.jpg'));
    await insertAsset('b-panel', original('two.jpg'));
    var isOpen = true;

    final ids = await adopt(
      buildService(),
      isStillOpen: () => isOpen,
      onAdopted: (_) => isOpen = false,
    );

    expect(ids, ['a-panel']);
    expect(encoder.asked, hasLength(1));
    expect((await asset('b-panel')).contentDigest, isNull);
  });

  test('a project closed while a picture is reduced is given no folder', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    var isOpen = true;
    final running = adopt(buildService(), isStillOpen: () => isOpen);
    await encoder.reached.future;
    isOpen = false;
    gate.complete();

    expect(await running, isEmpty);
    expect(Directory(p.join(tempDir.path, 'assets')).existsSync(), isFalse);
    expect((await asset('a-panel')).contentDigest, isNull);
  });

  for (final damaged in ['image', 'thumbnail']) {
    test('a damaged $damaged already under the name of the copy leaves the row alone', () async {
      final source = original('panel.jpg');
      await insertAsset('a-panel', source);
      final image = (await FakeOwnedImageEncoder().encode(
        File(source).readAsBytesSync(),
        alreadyReduced: false,
        spec: OcptOwnedImageSpec.storyboardPanelImage,
      ))!;
      final path = ocptOwnedImageRelativePath(
        assetId: 'a-panel',
        contentDigest: image.contentDigest,
      );
      ownedFile(damaged == 'image' ? path : ocptOwnedImageThumbnailPathOf(path))
        ..createSync(recursive: true)
        ..writeAsStringSync('half');
      final logger = FakeLogger();

      final result = await buildService(
        null,
        logger,
      ).adopt(database: replica.database, projectFilePath: projectFilePath);

      expect(result.value, isEmpty);
      expect((await asset('a-panel')).path, source);
      expect((await asset('a-panel')).contentDigest, isNull);
      expect(logger.recordsAtLevel(LogsLevel.warn), hasLength(1));
    });
  }

  test('a row pointed elsewhere while its picture was reduced is left alone', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final other = original('two.jpg', width: 90);
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final running = adopt(buildService());
    await encoder.reached.future;
    await replica.setColumns('assets', 'a-panel', {'path': other});
    gate.complete();

    expect(await running, isEmpty);
    expect((await asset('a-panel')).path, other);
    expect((await asset('a-panel')).contentDigest, isNull);
  });

  test('a picture replaced while it was being reduced is left alone', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final running = adopt(buildService());
    await encoder.reached.future;
    await replica.setColumns('assets', 'a-panel', {'is_deleted': 1});
    gate.complete();

    expect(await running, isEmpty);
    expect((await asset('a-panel')).contentDigest, isNull);
  });

  test('two runs at once copy each picture once', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final service = buildService();
    final first = adopt(service);
    final second = adopt(service);
    await encoder.reached.future;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    gate.complete();

    expect(await first, ['a-panel']);
    expect(await second, isEmpty);
    expect(encoder.asked, hasLength(1));
  });

  test('a database closed under a run is a failed status, never a throw', () async {
    await insertAsset('a-panel', original('one.jpg'));
    final gate = Completer<void>();
    encoder = _CountingEncoder(gate: gate);
    final database = OcptProjectDatabase.alongsideAnother(File(p.join(tempDir.path, 'c.ocpt')));
    await database.into(database.ocptAssetsTable).insert(await asset('a-panel'));
    final running = buildService().adopt(database: database, projectFilePath: projectFilePath);
    await encoder.reached.future;
    await database.close();
    gate.complete();

    expect((await running).status, OcptDatabaseStatus.databaseError);
  });

  test('a restore of a version taken before the copy leaves nothing to copy again', () async {
    await replica.insertProjectInfo();
    final path = original('panel.jpg');
    await insertAsset('a-panel', path);
    final before = await replica.createVersion('before the copy');
    await adopt(buildService());
    final copied = await asset('a-panel');
    File(path).deleteSync();

    await replica.restoreVersion(before);
    expect((await asset('a-panel')).path, copied.path);

    expect(await adopt(buildService()), isEmpty);
  });
  group('in a project shared through a relay', () {
    /// A picture of this computer, outside the folder of the project.
    late String outside;

    setUp(() async {
      projectFilePath = p.join(tempDir.path, 'project', 'movie.ocpt');
      Directory(p.dirname(projectFilePath)).createSync();
      outside = original('mine.jpg');
      await replica.database
          .into(replica.database.ocptSyncPairingsTable)
          .insert(
            OcptSyncPairingsTableCompanion.insert(
              projectId: 'project-1',
              relayBaseUrl: 'https://relay.example.org/',
            ),
          );
    });

    /// Have the path of the row [id] stamped by another device.
    Future<void> writtenElsewhere(String id) async {
      await (replica.database.update(replica.database.ocptRowFieldVersionsTable)
            ..where((table) => table.rowId.equals(id) & table.columnName.equals('path')))
          .write(const OcptRowFieldVersionsTableCompanion(deviceId: Value('device-z')));
    }

    test('sharing stopped, another device file is not read, copied or stamped', () async {
      await insertAsset('a-panel', outside);
      await writtenElsewhere('a-panel');
      // What stopping leaves: no pairing, and the cursor of the relay.
      await replica.database.delete(replica.database.ocptSyncPairingsTable).go();
      await replica.database
          .into(replica.database.ocptSyncRelayCursorsTable)
          .insert(OcptSyncRelayCursorsTableCompanion.insert(relayId: 'https://relay.example.org/'));
      final stamps = await replica.database
          .select(replica.database.ocptRowFieldVersionsTable)
          .get();

      late List<String> copied;
      final asked = await recordFileAccess(() async => copied = await adopt(buildService()));

      expect(copied, isEmpty);
      expect(asked.where((path) => path.contains('mine.jpg')), isEmpty);
      expect((await asset('a-panel')).path, outside);
      expect(
        await replica.database.select(replica.database.ocptRowFieldVersionsTable).get(),
        stamps,
      );
    });

    test('a file this device named is copied', () async {
      await insertAsset('a-panel', outside);

      expect(await adopt(buildService()), ['a-panel']);
    });

    test('a file another device named is not read', () async {
      await insertAsset('a-panel', outside);
      await writtenElsewhere('a-panel');

      expect(await adopt(buildService()), isEmpty);
      expect(encoder.asked, isEmpty);
      expect((await asset('a-panel')).path, outside);
    });

    test('a path no device stamped is copied', () async {
      await insertAsset('a-panel', outside);
      await (replica.database.delete(
        replica.database.ocptRowFieldVersionsTable,
      )..where((table) => table.rowId.equals('a-panel') & table.columnName.equals('path'))).go();

      expect(await adopt(buildService()), ['a-panel']);
    });

    test("a file of the asset's own folder is copied, whoever named it", () async {
      final inside = File(p.join(p.dirname(projectFilePath), 'assets', 'a-panel', 'board.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(testJpegBytes());
      await insertAsset('a-panel', inside.path);
      await writtenElsewhere('a-panel');

      expect(await adopt(buildService()), ['a-panel']);
    });

    test('a file elsewhere in the project folder is not, when another named it', () async {
      final inside = File(p.join(p.dirname(projectFilePath), 'imported', 'board.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(testJpegBytes());
      await insertAsset('a-panel', inside.path);
      await writtenElsewhere('a-panel');

      expect(await adopt(buildService()), isEmpty);
    });

    test("neither a link nor .. passes for the asset's folder", () async {
      final folder = p.dirname(projectFilePath);
      final link = Link(p.join(folder, 'link.jpg'))..createSync(outside);
      final linkedFolder = Link(p.join(folder, 'linked'))..createSync(p.dirname(outside));
      await insertAsset('a-link', link.path);
      await insertAsset('b-folder', p.join(linkedFolder.path, 'mine.jpg'));
      await insertAsset('c-up', p.join(folder, '..', 'originals', 'mine.jpg'));
      for (final id in ['a-link', 'b-folder', 'c-up']) {
        await writtenElsewhere(id);
      }

      expect(await adopt(buildService()), isEmpty);
      expect(encoder.asked, isEmpty);
    });

    test('files already beside the project are used, whoever named the row', () async {
      await insertAsset('a-panel', outside);
      expect(await adopt(buildService()), ['a-panel']);
      await (replica.database.update(replica.database.ocptAssetsTable)
            ..where((table) => table.id.equals('a-panel')))
          .write(OcptAssetsTableCompanion(path: Value(p.join(tempDir.path, 'their.jpg'))));
      await writtenElsewhere('a-panel');

      expect(await adopt(buildService()), ['a-panel']);
    });
  });
}
