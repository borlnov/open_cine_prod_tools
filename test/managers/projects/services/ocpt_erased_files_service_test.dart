// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_files_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// A store for which the file named [locked] is held by another program.
class _LockingStore extends OcptOwnedImageStore {
  /// The name of the file it cannot delete.
  final String locked;

  /// Class constructor
  const _LockingStore(this.locked);

  /// Refuse the locked file.
  @override
  void deleteFile(File file) {
    if (file.path.endsWith(locked)) {
      throw FileSystemException('locked', file.path);
    }
    super.deleteFile(file);
  }
}

/// Run the tests of the sweep of the files of erased people.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory directory;
  late OcptProjectDatabase database;
  const service = OcptErasedFilesService(logger: SilentLogger());

  String projectPath() => '${directory.path}/movie.ocpt';

  File fileOf(String relativePath) => File('${directory.path}/$relativePath');

  Future<void> write(String relativePath) async {
    await fileOf(relativePath).parent.create(recursive: true);
    await fileOf(relativePath).writeAsString(relativePath);
  }

  Future<void> addRow(
    String id, {
    String? personId,
    bool isDeleted = true,
    String path = '',
    String? contentDigest,
    String? thumbnailDigest,
  }) => database
      .into(database.ocptAssetsTable)
      .insert(
        OcptAssetsTableCompanion.insert(
          id: id,
          kind: OcptAssetKind.personPhoto,
          path: path,
          addedAt: DateTime(2026),
          isDeleted: Value(isDeleted),
          personId: Value(personId),
          contentDigest: Value(contentDigest),
          thumbnailDigest: Value(thumbnailDigest),
        ),
      );

  Future<void> erase(String personId) async {
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: personId, isDeleted: const Value(true)));
    await database
        .into(database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(personId: personId, erasedAt: DateTime(2026)),
        );
  }

  Future<bool> sweep() =>
      service.sweep(database: database, projectFilePath: projectPath()).valueOrFail;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ocpt_erased_files_');
    database = OcptProjectDatabase(File(projectPath()));
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  test('the folder of an erased row goes, and nothing else', () async {
    await erase('gone');
    await addRow('asset-1', personId: 'gone');
    await addRow('asset-2', personId: 'gone', contentDigest: 'aa');
    await addRow('asset-3', isDeleted: false, path: 'assets/asset-3/photo.jpg');
    await addRow('asset-4');
    for (final path in [
      'assets/asset-1/0123456789abcdef.jpg',
      'assets/asset-1/0123456789abcdef.thumb.jpg',
      'assets/asset-2/release.pdf',
      'assets/asset-2/release.pdf.part',
      'assets/asset-3/photo.jpg',
      'assets/asset-4/photo.jpg',
      'mine.pdf',
    ]) {
      await write(path);
    }

    expect(await sweep(), isTrue);

    expect(Directory('${directory.path}/assets/asset-1').existsSync(), isFalse);
    expect(Directory('${directory.path}/assets/asset-2').existsSync(), isFalse);
    expect(fileOf('assets/asset-3/photo.jpg').existsSync(), isTrue);
    expect(fileOf('assets/asset-4/photo.jpg').existsSync(), isTrue);
    expect(fileOf('mine.pdf').existsSync(), isTrue);
    expect(await sweep(), isFalse, reason: 'a second sweep has nothing left to do');
  });

  test('every file directly in the folder goes, whatever its name, and no sub-folder', () async {
    await erase('gone');
    await addRow('asset-1', personId: 'gone');
    await write('assets/asset-1/Release Ana.PDF');
    await write('assets/asset-1/x.heic');
    await write('assets/asset-1/sub/notes.txt');

    expect(await sweep(), isTrue);

    expect(fileOf('assets/asset-1/Release Ana.PDF').existsSync(), isFalse);
    expect(fileOf('assets/asset-1/x.heic').existsSync(), isFalse);
    expect(fileOf('assets/asset-1/sub/notes.txt').existsSync(), isTrue);
  });

  test('a link planted in or as the folder is not followed', () async {
    await erase('gone');
    await addRow('asset-1', personId: 'gone');
    await addRow('asset-2', personId: 'gone');
    await write('elsewhere/keep.jpg');
    await write('assets/asset-1/photo.jpg');
    await Link('${directory.path}/assets/asset-1/inside.jpg')
        .create('${directory.path}/elsewhere/keep.jpg');
    await Link('${directory.path}/assets/asset-1/folder').create('${directory.path}/elsewhere');
    await Link('${directory.path}/assets/asset-2').create('${directory.path}/elsewhere');

    await sweep();

    expect(fileOf('assets/asset-1/photo.jpg').existsSync(), isFalse);
    expect(fileOf('elsewhere/keep.jpg').existsSync(), isTrue);
  });

  test('a row whose id names no folder of its own removes nothing', () async {
    await erase('gone');
    await addRow('..', personId: 'gone');
    await write('photo.jpg');

    await sweep();

    expect(fileOf('photo.jpg').existsSync(), isTrue);
  });

  test('a preview sweeps nothing', () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    final outcome = await service.sweep(database: preview, projectFilePath: projectPath());

    expect(outcome.value, isFalse);
  });

  test('a digest a row to keep holds is shared, the others are to erase', () async {
    await erase('gone');
    await addRow('asset-1', personId: 'gone', contentDigest: 'own', thumbnailDigest: 'both');
    await addRow('asset-2', contentDigest: 'other', thumbnailDigest: 'both');

    final digests = await service.loadDigests(database: database).valueOrFail;

    expect(digests.toErase, {'own'});
    expect(digests.shared, {'both'});
  });

  test('a locked file does not keep the others of its folder', () async {
    await erase('gone');
    await addRow('asset-1', personId: 'gone');
    final names = ['aaaa.jpg', 'bbbb.jpg', 'cccc.jpg'];

    for (final locked in names) {
      for (final name in names) {
        await write('assets/asset-1/$name');
      }
      final locking = OcptErasedFilesService(
        logger: const SilentLogger(),
        store: _LockingStore(locked),
      );

      await locking.sweep(database: database, projectFilePath: projectPath()).valueOrFail;

      expect(
        [
          for (final entry in Directory('${directory.path}/assets/asset-1').listSync())
            entry.uri.pathSegments.last,
        ],
        [locked],
      );
    }
  });
}
