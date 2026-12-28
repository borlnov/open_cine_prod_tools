// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_location_sheet_photos_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';
import 'package:path/path.dart' as p;

import '../../../../../../on_set_photo_test_doubles.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve.
Widget _wrapInApp(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: SizedBox(width: 900, height: 900, child: child)),
);

/// A scouting photo of the location, referencing [path].
OcptAssetRef _photo(String id, String path) => OcptAssetRef(
  id: id,
  kind: OcptAssetKind.locationPhoto,
  path: path,
  localPath: path,
  label: "",
  addedAt: DateTime(2026),
  personId: null,
  locationId: "location-1",
  elementId: null,
  validFrom: null,
  validUntil: null,
);

/// Find the photo tiles of the card, which are private to its file.
Finder _tiles() =>
    find.byWidgetPredicate((widget) => widget.runtimeType.toString() == "_OcptPhotoTile");

/// Get the state of the tile showing the photo whose path is [path].
State _stateOfTileShowing(WidgetTester tester, String path) {
  final tile = find.ancestor(of: find.byTooltip(path), matching: _tiles());

  final image = find.descendant(of: tile, matching: find.byType(OcptReferencedImage));

  return tester.state(image);
}

/// Run the tests of [OcptLocationSheetPhotosCard].
void main() {
  testWidgets("removing a photo leaves the other tiles on their own state", (tester) async {
    final first = _photo("photo-1", "/missing/first.jpg");
    final second = _photo("photo-2", "/missing/second.jpg");
    final third = _photo("photo-3", "/missing/third.jpg");

    Widget card(List<OcptAssetRef> photos) => _wrapInApp(
      OcptLocationSheetPhotosCard(
        photos: photos,
        onPhotoAddRequested: null,
        onPhotoRemoved: (_) {},
      ),
    );

    await tester.pumpWidget(card([first, second, third]));
    final secondState = _stateOfTileShowing(tester, second.path);
    final thirdState = _stateOfTileShowing(tester, third.path);

    await tester.pumpWidget(card([second, third]));

    expect(_tiles(), findsNWidgets(2));
    expect(find.byTooltip(first.path), findsNothing);
    expect(_stateOfTileShowing(tester, second.path), same(secondState));
    expect(_stateOfTileShowing(tester, third.path), same(thirdState));
  });

  testWidgets("only a photo named by an address is a file not found", (tester) async {
    await tester.pumpWidget(
      _wrapInApp(
        OcptLocationSheetPhotosCard(
          photos: [
            _photo("photo-1", "assets/photo-1/0123456789abcdef.jpg"),
            _photo("photo-2", "/missing/second.jpg"),
          ],
          onPhotoAddRequested: null,
          onPhotoRemoved: null,
        ),
      ),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(_tiles().first));

    expect(find.text(tr.storyboardImageMissing), findsOneWidget);
    expect(find.text(tr.resourcesAssetFileMissing), findsOneWidget);
  });

  testWidgets("a picture is opened from the keyboard, and says it can be", (tester) async {
    final folder = Directory.systemTemp.createTempSync("ocpt_photos_card_");
    addTearDown(() => folder.deleteSync(recursive: true));
    final picture = File(p.join(folder.path, "set.jpg"))..writeAsBytesSync(testJpegBytes());
    await tester.pumpWidget(
      _wrapInApp(
        OcptLocationSheetPhotosCard(
          photos: [_photo("photo-1", picture.path)],
          onPhotoAddRequested: null,
          onPhotoRemoved: null,
        ),
      ),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(_tiles().first));
    expect(find.byTooltip(tr.resourcesOpenPhotoTooltip), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(OcptPhotoViewerDialog), findsOneWidget);
  });
}
