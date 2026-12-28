// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_event.dart';

import '../../../../managers/sync/services/ocpt_asset_transfer_test_doubles.dart' show eventually;
import 'ocpt_photo_files_test_doubles.dart';
import 'ocpt_viewed_photo_test_doubles.dart';

/// Run the tests of what the bloc of the photo files says of a photo which left the project.
void main() {
  late OcptProjectDatabase database;
  late OcptPhotoFilesBloc bloc;

  setUp(() async {
    database = await viewedPhotoDatabase('p1');
    bloc = OcptPhotoFilesBloc(
      syncManager: PhotoFilesSyncManager(),
      projectsManager: ViewedPhotoProjectsManager(database),
    )..add(const OcptPhotoViewedEvent(assetId: 'p1'));
    await pumpEventQueue();
  });

  tearDown(() async {
    await bloc.close();
    await database.close();
  });

  test('says nothing while the photo stays', () async {
    await (database.update(database.ocptAssetsTable))
        .write(const OcptAssetsTableCompanion(label: Value('Ada')));
    await pumpEventQueue();

    expect(bloc.state.removedIds, isEmpty);
  });

  test('says a photo removed, here or by what was received, has left', () async {
    await (database.update(database.ocptAssetsTable))
        .write(const OcptAssetsTableCompanion(isDeleted: Value(true)));

    await eventually(() => bloc.state.removedIds.contains('p1'));
  });

  test('says the photo of an erased person has left', () async {
    await database
        .into(database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(personId: 'ada', erasedAt: DateTime.utc(2026, 4)),
        );

    await eventually(() => bloc.state.removedIds.contains('p1'));
  });
}
