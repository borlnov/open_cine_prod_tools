// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_event.dart';

import 'ocpt_document_files_test_doubles.dart';
import 'ocpt_photo_files_test_doubles.dart';

/// Run the tests of the bloc of the photo files.
void main() {
  late PhotoFilesSyncManager manager;
  late OcptPhotoFilesBloc bloc;

  setUp(() {
    manager = PhotoFilesSyncManager();
    bloc = OcptPhotoFilesBloc(syncManager: manager);
  });

  tearDown(() => bloc.close());

  test('has the photos looked for again when files of theirs arrive, and no others', () async {
    manager.arrivals.add({OcptAssetKind.storyboardPanelImage, OcptAssetKind.document});
    await pumpEventQueue();
    expect(bloc.state.revision, 0);

    for (final kind in [
      OcptAssetKind.personPhoto,
      OcptAssetKind.locationPhoto,
      OcptAssetKind.elementPhoto,
    ]) {
      manager.arrivals.add({kind});
    }
    await pumpEventQueue();

    expect(bloc.state.revision, 3);
  });

  test('asks once for an image on its way, then has it looked for', () async {
    bloc
      ..add(const OcptPhotoImageRequestedEvent(assetId: 'p1'))
      ..add(const OcptPhotoImageRequestedEvent(assetId: 'p1'));
    await pumpEventQueue();
    expect(manager.asked, ['p1']);
    expect(bloc.state.requestedIds, {'p1'});

    manager.request.complete(OcptBlobStatus.ok);
    await pumpEventQueue();

    expect(bloc.state.requestedIds, isEmpty);
    expect(bloc.state.failures, isEmpty);
    expect(bloc.state.revision, 1);
  });

  test('keeps why an image did not come, until it is asked for again', () async {
    bloc.add(const OcptPhotoImageRequestedEvent(assetId: 'p1'));
    manager.request.complete(OcptBlobStatus.unreachable);
    await pumpEventQueue();

    expect(bloc.state.failures, {'p1': OcptBlobStatus.unreachable});
  });

  test('tells a project paired with a relay not reached yet apart from one not shared', () async {
    await bloc.close();
    manager.pairedProjectId = 'p1';
    bloc = OcptPhotoFilesBloc(syncManager: manager, projectsManager: DocumentFilesProjectsManager())
      ..add(const OcptPhotoImageRequestedEvent(assetId: 'p1'));
    manager.request.complete(OcptBlobStatus.unsupported);
    await pumpEventQueue();

    expect(bloc.state.failures, {'p1': OcptBlobStatus.unreachable});
  });
}
