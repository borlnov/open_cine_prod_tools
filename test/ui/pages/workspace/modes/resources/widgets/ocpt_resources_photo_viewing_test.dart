// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_location_sheet_photos_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_photo_slot.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_photo_viewer.dart';

import '../../../../../../on_set_photo_test_doubles.dart';
import '../../../../../widgets/ocpt_popup_dialog_test_doubles.dart';
import '../../../blocs/ocpt_photo_files_test_doubles.dart';
import '../../../blocs/ocpt_viewed_photo_test_doubles.dart';

/// Run the widget tests of the photos of the resources mode: what they draw, and what a tap on
/// them opens.
void main() {
  late Directory folder;
  late PhotoFilesSyncManager manager;
  late PoppingRouterManager router;
  late OcptAssetRef photo;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('ocpt_photo_viewing_test_');
    manager = PhotoFilesSyncManager();
    router = await registerPoppingRouter();
    photo = ownedPhoto(folder);
    imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => folder.deleteSync(recursive: true));

  void writeThumbnail() => File(photo.thumbnailLocalPath).writeAsBytesSync(testJpegBytes());
  void writeImage() => File(photo.localPath).writeAsBytesSync(testJpegBytes());

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    Size size = desktopSize,
    double textScale = 1,
    OcptProjectsManager? projectsManager,
  }) async {
    setWindow(tester, size);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: router.navigator,
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        locale: const Locale('en', 'GB'),
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: app!,
        ),
        home: BlocProvider(
          create: (context) =>
              OcptPhotoFilesBloc(syncManager: manager, projectsManager: projectsManager),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  Widget slot({VoidCallback? onPick, VoidCallback? onCleared, OcptAssetRef? of}) => Center(
    child: OcptResourcesPhotoSlot(
      photo: of ?? photo,
      caption: 'Ada Lovelace',
      placeholderBuilder: (context) => const Text('AL'),
      currentColorIndex: null,
      onPhotoPickRequested: onPick,
      onPhotoCleared: onCleared,
      onColorChanged: null,
    ),
  );

  /// Let a route or a menu open or close; a progress ring never settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder picturePath(String path) => find.byWidgetPredicate(
    (widget) => widget is Image && (widget.image as FileImage).file.path == path,
  );

  testWidgets('a tap opens the thumbnail and asks for the image, which then replaces it', (
    tester,
  ) async {
    writeThumbnail();
    await mount(tester, slot(onPick: () {}, onCleared: () {}));
    expect(picturePath(photo.thumbnailLocalPath), findsOneWidget);
    expect(manager.asked, isEmpty);

    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);

    expect(find.byType(OcptPhotoViewer), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Downloading the full photo…'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(manager.asked, ['p1']);

    writeImage();
    manager.request.complete(OcptBlobStatus.ok);
    await settle(tester);

    expect(find.text('Downloading the full photo…'), findsNothing);
    expect(
      find.descendant(of: find.byType(OcptPhotoViewer), matching: picturePath(photo.localPath)),
      findsOneWidget,
    );
  });

  testWidgets('without a network the thumbnail stays with a sentence, and the image that '
      'arrives later is shown', (tester) async {
    writeThumbnail();
    await mount(tester, slot());
    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);

    manager.request.complete(OcptBlobStatus.unreachable);
    await settle(tester);

    expect(
      find.text('The full photo could not be downloaded. Check your connection.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.descendant(
        of: find.byType(OcptPhotoViewer),
        matching: picturePath(photo.thumbnailLocalPath),
      ),
      findsOneWidget,
    );

    writeImage();
    manager.arrivals.add({OcptAssetKind.personPhoto});
    await settle(tester);

    expect(
      find.descendant(of: find.byType(OcptPhotoViewer), matching: picturePath(photo.localPath)),
      findsOneWidget,
    );
  });

  testWidgets('an image this device cannot write is told as such', (tester) async {
    writeThumbnail();
    await mount(tester, slot());
    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);

    manager.request.complete(OcptBlobStatus.notWritten);
    await settle(tester);

    expect(
      find.text('The file cannot be written on this device. Check the free space.'),
      findsOneWidget,
    );
  });

  testWidgets('a photo of which nothing is here yet is not told missing when the relay is '
      'not reached', (tester) async {
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => OcptPhotoViewerDialog.show(context, photo: photo, caption: 'Set'),
          child: const Text('show'),
        ),
      ),
    );
    await tester.tap(find.text('show'));
    await settle(tester);

    manager.request.complete(OcptBlobStatus.unreachable);
    await settle(tester);

    expect(
      find.text('The full photo could not be downloaded. Check your connection.'),
      findsOneWidget,
    );
  });

  testWidgets('the viewer closes when its photo is removed while it is read', (tester) async {
    writeThumbnail();
    writeImage();
    final database = (await tester.runAsync(() => viewedPhotoDatabase(photo.id)))!;
    addTearDown(database.close);
    await mount(tester, slot(), projectsManager: ViewedPhotoProjectsManager(database));
    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);
    expect(find.byType(OcptPhotoViewer), findsOneWidget);

    await tester.runAsync(() async {
      await (database.update(database.ocptAssetsTable))
          .write(const OcptAssetsTableCompanion(isDeleted: Value(true)));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    await settle(tester);

    expect(find.byType(OcptPhotoViewer), findsNothing);
  });

  testWidgets('a removal told while the viewer is closing leaves the page below', (tester) async {
    writeThumbnail();
    writeImage();
    final database = (await tester.runAsync(() => viewedPhotoDatabase(photo.id)))!;
    addTearDown(database.close);
    await mount(tester, slot(), projectsManager: ViewedPhotoProjectsManager(database));
    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);
    final bloc = tester.element(find.byType(OcptPhotoViewer)).read<OcptPhotoFilesBloc>();

    router.pop<void>();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    bloc.add(OcptPhotoRemovedEvent(assetId: photo.id));
    await settle(tester);
    await settle(tester);

    expect(find.byType(OcptPhotoViewer), findsNothing);
    expect(find.byType(OcptResourcesPhotoSlot), findsOneWidget);
  });

  testWidgets('a photo whose image is here is shown without asking for anything', (tester) async {
    writeThumbnail();
    writeImage();
    await mount(tester, slot());

    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);

    expect(
      find.descendant(of: find.byType(OcptPhotoViewer), matching: picturePath(photo.localPath)),
      findsOneWidget,
    );
    expect(manager.asked, isEmpty);
  });

  testWidgets('the system back and the cross close the viewer', (tester) async {
    writeImage();
    await mount(tester, slot(), size: const Size(390, 844));

    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(OcptPhotoViewer), findsNothing);
    expect(find.byType(OcptResourcesPhotoSlot), findsOneWidget);

    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(find.byType(OcptPhotoViewer), findsNothing);
  });

  testWidgets('replace and remove stay behind the button of a slot showing a photo', (
    tester,
  ) async {
    writeThumbnail();
    var picked = 0;
    var cleared = 0;
    await mount(tester, slot(onPick: () => picked++, onCleared: () => cleared++));

    await tester.tap(find.byIcon(Icons.more_horiz));
    await settle(tester);
    expect(find.byType(OcptPhotoViewer), findsNothing);
    await tester.tap(find.text('Replace the photo…'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await settle(tester);
    await tester.tap(find.text('Remove the photo'));
    await settle(tester);

    expect((picked, cleared), (1, 1));
  });

  testWidgets('a slot with no file opens its menu on a tap, as before', (tester) async {
    await mount(tester, slot(onPick: () {}, onCleared: () {}));
    expect(find.text('AL'), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz), findsNothing);

    await tester.tap(find.byType(OcptResourcesPhotoSlot));
    await settle(tester);

    expect(find.byType(OcptPhotoViewer), findsNothing);
    expect(find.text('Replace the photo…'), findsOneWidget);
  });

  testWidgets('a scouting photo opens on a tap, and its cross still removes it', (tester) async {
    photo = ownedPhoto(folder, kind: OcptAssetKind.locationPhoto);
    writeThumbnail();
    writeImage();
    final removed = <String>[];
    await mount(
      tester,
      OcptLocationSheetPhotosCard(
        photos: [photo],
        onPhotoAddRequested: null,
        onPhotoRemoved: removed.add,
      ),
    );
    expect(picturePath(photo.thumbnailLocalPath), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(removed, ['p1']);
    expect(find.byType(OcptPhotoViewer), findsNothing);

    await tester.tap(picturePath(photo.thumbnailLocalPath), warnIfMissed: false);
    await settle(tester);
    expect(find.byType(OcptPhotoViewer), findsOneWidget);
  });

  testWidgets('a photo arriving draws without touching what is typed', (tester) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await mount(
      tester,
      Column(
        children: [
          TextField(controller: controller, focusNode: focus),
          slot(),
        ],
      ),
    );
    await tester.enterText(find.byType(TextField), 'half a wor');

    writeThumbnail();
    manager.arrivals.add({OcptAssetKind.personPhoto});
    await settle(tester);

    expect(picturePath(photo.thumbnailLocalPath), findsOneWidget);
    expect(controller.text, 'half a wor');
    expect(focus.hasFocus, isTrue);
  });

  for (final textScale in [1.0, 1.3]) {
    testWidgets('fits a phone at text scale $textScale', (tester) async {
      writeThumbnail();
      await mount(
        tester,
        Column(
          children: [
            slot(onPick: () {}, onCleared: () {}),
            OcptLocationSheetPhotosCard(
              photos: [photo],
              onPhotoAddRequested: () {},
              onPhotoRemoved: (_) {},
            ),
          ],
        ),
        size: const Size(390, 844),
        textScale: textScale,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(OcptResourcesPhotoSlot));
      await settle(tester);
      expect(tester.takeException(), isNull);
      manager.request.complete(OcptBlobStatus.unreachable);
      await settle(tester);

      expect(find.byType(OcptPhotoViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
