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
  late ViewedPhotoProjectsManager projects;
  final viewer = Object();

  setUp(() async {
    database = await viewedPhotoDatabase('p1');
    bloc = OcptPhotoFilesBloc(
      syncManager: PhotoFilesSyncManager(),
      projectsManager: projects = ViewedPhotoProjectsManager(database),
    )..add(OcptPhotoViewedEvent(assetId: 'p1', viewer: viewer));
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

  Future<void> setDeleted({required bool isDeleted}) => database
      .update(database.ocptAssetsTable)
      .write(OcptAssetsTableCompanion(isDeleted: Value(isDeleted)));

  test('stops watching the photo once its viewer closed', () async {
    bloc.add(OcptPhotoViewClosedEvent(viewer: viewer));
    await pumpEventQueue();

    await setDeleted(isDeleted: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(bloc.state.removedIds, isEmpty);
  });

  test('keeps watching a photo read again while its first viewer closes', () async {
    bloc
      ..add(const OcptPhotoViewedEvent(assetId: 'p1', viewer: Object()))
      ..add(OcptPhotoViewClosedEvent(viewer: viewer));
    await pumpEventQueue();

    await setDeleted(isDeleted: true);

    await eventually(() => bloc.state.removedIds.contains('p1'));
  });

  test('says again that a photo brought back and read again has left', () async {
    await setDeleted(isDeleted: true);
    await eventually(() => bloc.state.removedIds.contains('p1'));
    bloc.add(OcptPhotoViewClosedEvent(viewer: viewer));
    await setDeleted(isDeleted: false);
    bloc.add(OcptPhotoViewedEvent(assetId: 'p1', viewer: viewer));
    await pumpEventQueue();
    expect(bloc.state.removedIds, isEmpty);

    await setDeleted(isDeleted: true);

    await eventually(() => bloc.state.removedIds.contains('p1'));
  });

  test('a project closed while the photo is looked for raises nothing', () async {
    projects.closeProject();

    await setDeleted(isDeleted: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(bloc.state.removedIds, isEmpty);
  });
}
