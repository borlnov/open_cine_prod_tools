// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Build a database holding the photo [assetId] of the person `ada`.
Future<OcptProjectDatabase> viewedPhotoDatabase(String assetId) async {
  final database = OcptProjectDatabase.memory();
  await database
      .into(database.ocptAssetsTable)
      .insert(
        OcptAssetsTableCompanion.insert(
          id: assetId,
          kind: OcptAssetKind.personPhoto,
          path: 'assets/$assetId/0123456789abcdef.jpg',
          personId: const Value('ada'),
          addedAt: DateTime.utc(2026, 3),
        ),
      );

  return database;
}

/// An open project over a database of its own.
// ignore: avoid_implementing_value_types, a double nothing compares
class ViewedPhotoProject extends Fake implements OcptOpenProjectModel {
  /// The database of the file, which is also the one shown.
  @override
  final OcptProjectDatabase fileDatabase;

  /// Whether the project is closed, which makes its database unreadable.
  final closed = <bool>[];

  /// The database shown.
  @override
  OcptProjectDatabase get database =>
      closed.isNotEmpty ? throw StateError('the project is closed') : fileDatabase;

  /// Class constructor
  ViewedPhotoProject(this.fileDatabase);
}

/// A projects manager with a project open over a database.
class ViewedPhotoProjectsManager extends Fake implements OcptProjectsManager {
  /// The project open.
  @override
  final OcptOpenProjectModel currentProject;

  /// Close the project under whoever reads it.
  void closeProject() => (currentProject as ViewedPhotoProject).closed.add(true);

  /// Class constructor
  ViewedPhotoProjectsManager(OcptProjectDatabase database)
    : currentProject = ViewedPhotoProject(database);
}
