// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_tile.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_photo_viewer.dart';

/// Mount [child] on a phone-sized surface.
Future<void> _mount(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

/// Build a tile in [state], naming [deviceName] when it is given.
Widget _tile(OcptAssetTransferState state, {String? deviceName, ValueChanged<String>? onTapped}) =>
    Center(
      child: SizedBox(
        width: 120,
        child: OcptOnSetPhotoTile(
          photo: (
            id: 'p1',
            caption: 'Cuff',
            thumbnailPath: '/nowhere/p1.thumb.jpg',
            transfer: state,
            deviceName: deviceName,
          ),
          onTapped: onTapped,
        ),
      ),
    );

/// Build a viewer of a photo whose files stand as [transfer] says.
Widget _viewer(OcptAssetTransferEntry transfer, {OcptBlobStatus? failure}) => Builder(
  builder: (context) => OcptPhotoViewer(
    imagePath: '/nowhere/p1.jpg',
    caption: 'Cuff',
    waiting: ocptOnSetPhotoWaitingOf(
      Tr.of(context),
      transfer,
      thumbnailPath: '/nowhere/p1.thumb.jpg',
      failure: failure,
    ),
    onClosed: () {},
  ),
);

/// An entry in [state] for the viewer.
OcptAssetTransferEntry _entry(OcptAssetTransferState state, {bool isNotOnRelay = false}) =>
    OcptAssetTransferEntry(
      state: state,
      isImageDownloading: !isNotOnRelay,
      isImageNotOnRelay: isNotOnRelay,
      isThumbnailOnDevice: true,
      isImageOnDevice: false,
      deviceName: null,
    );

/// Run the widget tests of the states a shared photo is shown in.
void main() {
  group('the photo tile', () {
    testWidgets('on its way: a grey tile with a cloud, its caption, and a tap that does nothing', (
      tester,
    ) async {
      String? tapped;
      await _mount(
        tester,
        _tile(OcptAssetTransferState.thumbnailPending, onTapped: (id) => tapped = id),
      );

      expect(find.byIcon(Icons.cloud_download_outlined), findsOneWidget);
      expect(find.text('On its way'), findsOneWidget);
      expect(find.text('Cuff'), findsNothing);
      await tester.tap(find.byType(InkWell));
      expect(tapped, isNull);
    });

    testWidgets('not on the relay: crossed, names the device, and a tap explains', (tester) async {
      String? tapped;
      await _mount(
        tester,
        _tile(
          OcptAssetTransferState.notOnRelay,
          deviceName: 'Julie',
          onTapped: (id) => tapped = id,
        ),
      );

      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.text("On Julie's device"), findsOneWidget);
      await tester.tap(find.byType(InkWell));
      await tester.pump();
      expect(find.textContaining('has not reached the relay yet'), findsOneWidget);
      expect(tapped, isNull);
    });

    testWidgets('not on the relay and from an unnamed device: says another device', (tester) async {
      await _mount(tester, _tile(OcptAssetTransferState.notOnRelay));

      expect(find.text('On another device'), findsOneWidget);
    });

    testWidgets('waiting to upload: the thumbnail with an arrow badge, and a working tap', (
      tester,
    ) async {
      String? tapped;
      await _mount(
        tester,
        _tile(OcptAssetTransferState.waitingToUpload, onTapped: (id) => tapped = id),
      );

      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      expect(find.text('Cuff'), findsOneWidget);
      await tester.tap(find.byType(InkWell));
      expect(tapped, 'p1');
    });

    for (final state in [
      OcptAssetTransferState.onDevice,
      OcptAssetTransferState.thumbnailOnly,
      OcptAssetTransferState.notShared,
    ]) {
      testWidgets('$state: the thumbnail alone, with no badge, and a working tap', (tester) async {
        String? tapped;
        await _mount(tester, _tile(state, onTapped: (id) => tapped = id));

        expect(find.byIcon(Icons.arrow_upward), findsNothing);
        expect(find.byIcon(Icons.cloud_download_outlined), findsNothing);
        expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
        expect(find.text('Cuff'), findsOneWidget);
        await tester.tap(find.byType(InkWell));
        expect(tapped, 'p1');
      });
    }
  });

  group('the photo viewer', () {
    testWidgets('with the thumbnail only: a progress ring and the download line', (tester) async {
      await _mount(tester, _viewer(_entry(OcptAssetTransferState.thumbnailOnly)));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Downloading the full photo…'), findsOneWidget);
    });

    testWidgets('with the thumbnail only and the image not on the relay: says so, no ring', (
      tester,
    ) async {
      await _mount(
        tester,
        _viewer(_entry(OcptAssetTransferState.thumbnailOnly, isNotOnRelay: true)),
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('The full photo has not been sent to the relay yet.'), findsOneWidget);
    });

    for (final (failure, sentence) in [
      (
        OcptBlobStatus.unreachable,
        'The full photo could not be downloaded. Check your connection.',
      ),
      (
        OcptBlobStatus.notWritten,
        'The file cannot be written on this device. Check the free space.',
      ),
    ]) {
      testWidgets('an image that did not come, $failure: says why, no ring', (tester) async {
        await _mount(
          tester,
          _viewer(
            const OcptAssetTransferEntry(
              state: OcptAssetTransferState.thumbnailOnly,
              isImageDownloading: false,
              isImageNotOnRelay: false,
              isThumbnailOnDevice: true,
              isImageOnDevice: false,
              deviceName: null,
            ),
            failure: failure,
          ),
        );

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(sentence), findsOneWidget);
      });
    }

    testWidgets('with the image on the device: the sharp image, no ring', (tester) async {
      await _mount(tester, _viewer(_entry(OcptAssetTransferState.onDevice)));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('waiting to upload and not shared: the viewer works as it always did', (
      tester,
    ) async {
      await _mount(tester, _viewer(_entry(OcptAssetTransferState.waitingToUpload)));
      expect(find.byType(InteractiveViewer), findsOneWidget);

      await _mount(tester, _viewer(OcptAssetTransferEntry.unknown));
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });

  group('the continuity sheet', () {
    OcptOnSetContinuitySheet sheet({required bool isRelayWithoutPhotos}) =>
        OcptOnSetContinuitySheet(
          title: 'Continuity',
          characters: const [],
          selectedRoleId: null,
          sections: const [],
          emptyLine: null,
          isRelayWithoutPhotos: isRelayWithoutPhotos,
          onFilterChanged: (_) {},
          onNoteTapped: null,
          onNoteRequested: null,
          onPhotoTapped: null,
          onPhotoRequested: null,
          onAllShotsRequested: () {},
          onClosed: () {},
        );

    testWidgets('says once that the relay carries no photos when it does not', (tester) async {
      await _mount(tester, sheet(isRelayWithoutPhotos: true));

      expect(find.text('This relay does not carry photos yet'), findsOneWidget);
    });

    testWidgets('says nothing of it otherwise', (tester) async {
      await _mount(tester, sheet(isRelayWithoutPhotos: false));

      expect(find.text('This relay does not carry photos yet'), findsNothing);
    });
  });
}
