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
import 'package:open_cine_prod_tools/models/ocpt_location.dart';
import 'package:open_cine_prod_tools/models/ocpt_location_availability.dart';
import 'package:open_cine_prod_tools/models/ocpt_set.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_set_editable_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_location_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_location_sheet_address_card.dart';

/// Builds a minimal [OcptLocation] for these tests.
OcptLocation _location({
  String id = "l1",
  String name = "La maison des Pains",
  String? contactPersonId,
  OcptPermitStatus permitStatus = OcptPermitStatus.toRequest,
  DateTime? permitDate,
  List<OcptSet> sets = const [],
  List<OcptAssetRef> photos = const [],
  OcptAssetRef? permitDocument,
  List<OcptLocationAvailability> availabilities = const [],
}) => OcptLocation(
  id: id,
  name: name,
  colorIndex: 0,
  addressLine1: "",
  addressLine2: "",
  postalCode: "",
  city: "",
  region: "",
  country: "",
  latitude: null,
  longitude: null,
  contactPersonId: contactPersonId,
  contactNotes: "",
  permitStatus: permitStatus,
  permitLabel: "",
  permitDate: permitDate,
  permitAssetId: null,
  parkingNotes: "",
  powerNotes: "",
  facilitiesNotes: "",
  constraintsNotes: "",
  notes: "",
  sets: sets,
  photos: photos,
  permitDocument: permitDocument,
  availabilities: availabilities,
);

/// Type into the field [finder] finds, turn the screen from [from] px wide to [to], and tell
/// that the field kept its focus and its state.
Future<void> _expectTypingSurvives(
  WidgetTester tester,
  Finder finder, {
  required double from,
  required double to,
}) async {
  tester.view.physicalSize = Size(from, 4000);
  await tester.pumpAndSettle();
  await tester.enterText(finder, "12");
  await tester.pump();
  final editableFinder = find.descendant(of: finder, matching: find.byType(EditableText));
  final state = tester.state(editableFinder);

  tester.view.physicalSize = Size(to, 4000);
  await tester.pumpAndSettle();

  // The very same field, still focused: what it holds that was not reported yet is still there.
  expect(tester.state(editableFinder), same(state));
  expect(tester.widget<EditableText>(editableFinder).focusNode.hasFocus, isTrue);
}

/// Load the app's own fonts, the test font being far wider than the ones the app draws with.
Future<void> _loadFont() async {
  final loader = FontLoader("Roboto");
  for (final weight in ["Regular", "Medium", "SemiBold", "Bold"]) {
    loader.addFont(
      Future.value(
        ByteData.sublistView(File("assets/fonts/roboto/Roboto-$weight.ttf").readAsBytesSync()),
      ),
    );
  }
  await loader.load();
}

/// Pump a location's sheet on the screen of the test.
Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: 900,
          height: 2400,
          child: OcptLocationSheet(
            location: _location(),
            contact: null,
            people: const [],
            scenes: const [],
            otherLocations: const [],
            assignedSceneIds: const {},
            suggestedSetIdBySceneId: const {},
            setIdsWithPlan: const {},
            fieldValueOf: (field) => "",
            onFieldChanged: (field, rawValue) {},
            onColorChanged: (colorIndex) {},
            onPermitStatusChanged: (status) {},
            onPermitDateChanged: (date) {},
            onContactChanged: (personId) {},
            onPersonSheetOpenRequested: (personId) {},
            setFieldValueOf: (setId, field) => switch (field) {
              OcptSetField.name => "Cuisine",
              OcptSetField.notes => "",
            },
            onSetFieldChanged: (setId, field, rawValue) {},
            onSetAdded: () {},
            onSetRemoved: (setId) {},
            onSetLocationChanged: (setId, locationId) {},
            onSceneAssigned: (sceneId, setId) {},
            onSceneRemoved: (sceneId, setId) {},
            onOpenSetInShotListRequested: (setId) {},
            onPhotoAddRequested: () {},
            onPhotoRemoved: (assetId) {},
            onPermitDocumentPickRequested: () {},
            onPermitDocumentCleared: () {},
            onPermitDocumentValidFromChanged: (date) {},
            onPermitDocumentValidUntilChanged: (date) {},
            onAvailabilityUpdated: (
              id, {
              required startDate,
              required endDate,
              required weekdays,
              required slot,
              required startMinute,
              required endMinute,
              required kind,
              required note,
              required bases,
            }) {},
            onAvailabilityAdded: ({
              required startDate,
              required endDate,
              required weekdays,
              required slot,
              required startMinute,
              required endMinute,
            }) {},
            onAvailabilityRemoved: (id) {},
            onDeleteRequested: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Run the tests of the location sheet on a phone.
void main() {
  setUpAll(_loadFont);

  for (final (from, to) in [(390.0, 780.0), (780.0, 390.0)]) {
    testWidgets("keeps what is being typed from $from px to $to px", (tester) async {
      tester.view.physicalSize = Size(from, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpSheet(tester);

      // The name in the header, then a field of the first card.
      await _expectTypingSurvives(tester, find.byType(TextField).first, from: from, to: to);
      final address = find.descendant(
        of: find.byType(OcptLocationSheetAddressCard),
        matching: find.byType(TextField),
      );
      await _expectTypingSurvives(tester, address.first, from: from, to: to);
    });
  }

  testWidgets("the header fits a narrow phone with large text", (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale("fr")];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpSheet(tester);

    expect(tester.takeException(), isNull);
  });
}
