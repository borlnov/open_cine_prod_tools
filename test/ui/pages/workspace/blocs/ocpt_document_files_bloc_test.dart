// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_open_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_state.dart';

import 'ocpt_document_files_test_doubles.dart';

/// The document the openings of these tests are asked of.
final _asset = OcptAssetRef(
  id: 'd1',
  kind: OcptAssetKind.document,
  path: 'assets/d1/0123456789abcdef.pdf',
  localPath: '/tmp/assets/d1/0123456789abcdef.pdf',
  label: 'release.pdf',
  addedAt: DateTime(2026),
  personId: null,
  locationId: null,
  elementId: null,
  validFrom: null,
  validUntil: null,
);

/// Run the tests of [OcptDocumentFilesBloc].
void main() {
  late DocumentFilesSyncManager syncManager;
  late DocumentFilesOpeningService openingService;
  late OcptDocumentFilesBloc bloc;

  Future<OcptDocumentFilesState> waitFor(bool Function(OcptDocumentFilesState) test) async =>
      test(bloc.state)
      ? bloc.state
      : bloc.stream.firstWhere(test).timeout(const Duration(seconds: 5));

  setUp(() async {
    syncManager = DocumentFilesSyncManager();
    openingService = DocumentFilesOpeningService();
    bloc = OcptDocumentFilesBloc(
      projectsManager: DocumentFilesProjectsManager(),
      syncManager: syncManager,
      openingService: openingService,
      isMobile: false,
    );
    await waitFor((state) => state.files.isNotEmpty);
  });
  tearDown(() => bloc.close());

  void download() => bloc.add(const OcptDocumentFileDownloadRequestedEvent(assetId: 'd1'));

  test('shows a download on its way until the file is there', () async {
    download();
    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.downloading);

    syncManager.files = {'d1': OcptDocumentFileState.onDevice};
    syncManager.request.complete(OcptBlobStatus.ok);

    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.onDevice);
    expect(syncManager.asked, ['d1']);
  });

  test('tells a download that brought nothing, and tries again', () async {
    download();
    syncManager.request.complete(OcptBlobStatus.unknownBlob);
    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.unreachable);

    syncManager.request = Completer();
    download();
    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.downloading);
    syncManager.request.complete(OcptBlobStatus.ok);
    await waitFor((s) => s.requestedIds.isEmpty);
    expect(syncManager.asked, ['d1', 'd1']);
  });

  test('forgets a failed download once files are transferred again', () async {
    download();
    syncManager.request.complete(OcptBlobStatus.unsupported);
    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.unreachable);

    syncManager
      ..isTransferringAssets = true
      ..transfers.add(null);

    await waitFor((s) => s.fileStateOf('d1') == OcptDocumentFileState.elsewhere);
  });

  test('reads again when a transfer moves, a file arrives or an asset changes', () async {
    Future<void> expectRead(OcptDocumentFileState state, void Function() signal) async {
      syncManager.files = {'d1': state};
      signal();
      await waitFor((s) => s.files['d1'] == state);
    }

    await expectRead(OcptDocumentFileState.notOnRelay, () => syncManager.transfers.add(null));
    await expectRead(
      OcptDocumentFileState.onDevice,
      () => syncManager.arrivals.add({OcptAssetKind.receipt}),
    );
    await expectRead(
      OcptDocumentFileState.missing,
      () => syncManager.applied.add(
        const OcptAppliedChanges(tableNames: {'assets'}, screenplayIds: {}),
      ),
    );
  });

  test('opens a file, and tells when the system does not', () async {
    openingService.answer = OcptDocumentOpenStatus.failed;
    syncManager.files = {'d1': OcptDocumentFileState.onDevice};

    bloc.add(OcptDocumentFileOpenRequestedEvent(asset: _asset));
    await waitFor((s) => s.failedOpenIds.contains('d1'));

    openingService.answer = OcptDocumentOpenStatus.opened;
    bloc.add(OcptDocumentFileOpenRequestedEvent(asset: _asset));
    await waitFor((s) => s.failedOpenIds.isEmpty);
    expect(openingService.opened.first, (_asset.localPath, true));
  });

  test('reads the file again after a failed opening', () async {
    syncManager.files = {'d1': OcptDocumentFileState.onDevice};
    syncManager.transfers.add(null);
    await waitFor((s) => s.files['d1'] == OcptDocumentFileState.onDevice);
    openingService.answer = OcptDocumentOpenStatus.failed;
    // Deleted by hand: nothing announces it.
    syncManager.files = {'d1': OcptDocumentFileState.elsewhere};

    bloc.add(OcptDocumentFileOpenRequestedEvent(asset: _asset));

    await waitFor((s) => s.files['d1'] == OcptDocumentFileState.elsewhere);
    await waitFor((s) => s.failedOpenIds.isEmpty);
  });

  test('takes the line out of its download when the states cannot be read', () async {
    download();
    await waitFor((s) => s.requestedIds.contains('d1'));
    syncManager.readError = StateError('closed');
    syncManager.request.complete(OcptBlobStatus.ok);

    await waitFor((s) => s.requestedIds.isEmpty);
  });
}
