// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_image_rights_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_photo_slot.dart';

/// Run the tests of what the person sheet shows while a file is being added.
void main() {
  /// Pump [child] at the width of a phone.
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  testWidgets("the photo slot says a photo is being added, and offers no other", (tester) async {
    await pump(
      tester,
      OcptResourcesPhotoSlot(
        photo: null,
        caption: '',
        placeholderBuilder: (context) => const SizedBox(),
        currentColorIndex: null,
        onPhotoPickRequested: () {},
        onPhotoCleared: () {},
        onColorChanged: null,
        isImporting: true,
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(MenuAnchor), findsNothing);
  });

  testWidgets("the release card says a document is being added, and offers no other", (
    tester,
  ) async {
    await pump(
      tester,
      OcptPersonSheetImageRightsCard(
        status: OcptImageRightsStatus.signed,
        date: null,
        onStatusChanged: null,
        onDateChanged: null,
        document: null,
        onDocumentPickRequested: () {},
        onDocumentCleared: () {},
        isImporting: true,
      ),
    );

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.attach_file), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
