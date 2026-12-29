// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_avatar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_photo_slot.dart';

import 'ocpt_person_sheet_test_doubles.dart' show testPerson;

/// An element nobody named.
const _element = OcptElement(
  id: "e1",
  category: OcptElementCategory.prop,
  subCategory: "",
  name: "",
  code: "ACC-1",
  quantity: "",
  sourceKind: OcptElementSourceKind.owned,
  status: OcptElementStatus.toFind,
  ownerPersonId: null,
  ownerNotes: "",
  broughtByPersonId: null,
  storageNotes: "",
  isSecured: false,
  isReadyForShoot: false,
  isReturned: false,
  returnDate: null,
  returnMinute: null,
  cost: null,
  purposeNotes: "",
  notes: "",
  photoAssetId: null,
  photo: null,
  sceneLinks: [],
  roleLinks: [],
);

/// Get what the viewer of the photo slot [child] holds is titled with.
Future<String> _captionOf(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(body: SizedBox(width: 900, height: 900, child: child)),
    ),
  );
  await tester.pump();

  return tester.widget<OcptResourcesPhotoSlot>(find.byType(OcptResourcesPhotoSlot)).caption;
}

/// Run the tests of what the photo of an unnamed record is titled with.
void main() {
  testWidgets("a person nobody named is told unnamed", (tester) async {
    final caption = await _captionOf(
      tester,
      OcptPersonSheetAvatar(
        person: testPerson(),
        onPhotoPickRequested: null,
        onPhotoCleared: null,
        onColorChanged: null,
      ),
    );

    expect(caption, "Unnamed person");
  });

  testWidgets("an element nobody named is told unnamed", (tester) async {
    final caption = await _captionOf(
      tester,
      OcptElementSheetHeader(
        element: _element,
        fieldValueOf: (field) => "",
        onFieldChanged: null,
        onCategoryChanged: null,
        onPhotoPickRequested: null,
        onPhotoCleared: null,
      ),
    );

    expect(caption, "Unnamed element");
  });
}
