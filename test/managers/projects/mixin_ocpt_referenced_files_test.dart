// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/mixin_ocpt_referenced_files.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:path/path.dart' as p;

import '../../on_set_photo_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// An open project: its file, and the database on screen, which is another one in a preview.
// ignore: avoid_implementing_value_types, only what the mixin reads is answered
class _Project extends Fake implements OcptOpenProjectModel {
  /// The path of the project file.
  @override
  final String path;

  /// The database the modes read.
  @override
  final OcptProjectDatabase database;

  /// The database of the project file.
  @override
  final OcptProjectDatabase fileDatabase;

  /// Class constructor
  _Project(this.path, this.fileDatabase, [OcptProjectDatabase? shown])
    : database = shown ?? fileDatabase;
}

/// A logger the mixin never reaches, its service being replaced.
class _UnusedLogger extends Fake implements LogsHelper {}

/// Preferences the mixin never reaches, its service being replaced.
class _UnusedProperties extends Fake implements OcptPropertiesManager {}

/// An encoder telling when the first picture reaches it, held back until a test lets it go.
class _GatedEncoder extends FakeOwnedImageEncoder {
  /// Completed when the first picture reaches the encoder.
  final Completer<void> reached = Completer<void>();

  /// Class constructor
  _GatedEncoder({super.gate});

  /// Tell [reached], then encode as the fake does.
  @override
  Future<OcptEncodedImage?> encode(
    Uint8List source, {
    required bool alreadyReduced,
    required OcptOwnedImageSpec spec,
  }) {
    if (!reached.isCompleted) {
      reached.complete();
    }

    return super.encode(source, alreadyReduced: alreadyReduced, spec: spec);
  }
}

/// The mixin over a project a test chooses.
class _Manager with MixinOcptReferencedFiles {
  /// What reduces the pictures.
  final OcptOwnedImageEncoder encoder;

  /// The project open.
  @override
  OcptOpenProjectModel? currentProject;

  /// The service, over [encoder].
  final OcptReferencedFileAdoptionService _service;

  /// Get [_service], in place of the one the mixin builds.
  @override
  OcptReferencedFileAdoptionService get referencedFileAdoptionService => _service;

  /// Get the unused logger.
  @override
  LogsHelper get settingsLogger => _UnusedLogger();

  /// Get the unused preferences.
  @override
  OcptPropertiesManager get recentProjectsStore => _UnusedProperties();

  /// Class constructor
  _Manager(this.encoder)
    : _service = OcptReferencedFileAdoptionService(
        logger: const SilentLogger(),
        deviceId: () async => 'device-a',
        encoder: encoder,
        joinedProjects: _noneJoined,
      );
}

/// Run the tests of [MixinOcptReferencedFiles].
void main() {
  late Directory tempDir;
  final databases = <OcptProjectDatabase>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_referenced_images_mixin_');
  });

  tearDown(() async {
    for (final database in databases) {
      await database.close();
    }
    databases.clear();
    await tempDir.delete(recursive: true);
  });

  /// Open a project file holding one panel image referenced by an absolute path.
  Future<_Project> project(String name, {OcptProjectDatabase? shown}) async {
    final directory = Directory(p.join(tempDir.path, name))..createSync();
    final original = File(p.join(directory.path, 'drawing.jpg'))..writeAsBytesSync(testJpegBytes());
    final database = OcptProjectDatabase.alongsideAnother(
      File(p.join(directory.path, 'movie.ocpt')),
    );
    databases.add(database);
    for (final target in [database, ?shown]) {
      await target
          .into(target.ocptAssetsTable)
          .insert(
            OcptAssetsTableCompanion.insert(
              id: 'a-panel',
              kind: OcptAssetKind.storyboardPanelImage,
              path: original.path,
              addedAt: DateTime.utc(2026, 3),
            ),
          );
    }

    return _Project(p.join(directory.path, 'movie.ocpt'), database, shown);
  }

  Future<OcptAssetRow> assetOf(OcptProjectDatabase database) =>
      database.select(database.ocptAssetsTable).getSingle();

  test('a run stops when another project is opened, and writes in neither', () async {
    final first = await project('first');
    final second = await project('second');
    final gate = Completer<void>();
    final encoder = _GatedEncoder(gate: gate);
    final manager = _Manager(encoder)..currentProject = first;

    final running = manager.adoptReferencedFiles();
    await encoder.reached.future;
    manager.currentProject = second;
    gate.complete();
    final result = await running;

    expect(result.status, OcptDatabaseStatus.ok);
    expect(result.value, isEmpty);
    expect((await assetOf(first.fileDatabase)).contentDigest, isNull);
    expect((await assetOf(second.fileDatabase)).contentDigest, isNull);
    expect(Directory(p.join(tempDir.path, 'first', 'assets')).existsSync(), isFalse);
    expect(Directory(p.join(tempDir.path, 'second', 'assets')).existsSync(), isFalse);
  });

  test('a version previewed during a run leaves it writing the project file', () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    databases.add(preview);
    final open = await project('movie', shown: preview);
    final gate = Completer<void>();
    final encoder = _GatedEncoder(gate: gate);
    final manager = _Manager(encoder)..currentProject = _Project(open.path, open.fileDatabase);

    final running = manager.adoptReferencedFiles();
    await encoder.reached.future;
    manager.currentProject = open;
    gate.complete();
    final result = await running;

    expect(result.value, ['a-panel']);
    expect((await assetOf(open.fileDatabase)).contentDigest, isNotNull);
    expect((await assetOf(preview)).contentDigest, isNull);
  });
}
