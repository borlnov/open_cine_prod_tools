// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_location.dart';
import 'package:open_cine_prod_tools/models/ocpt_set.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_locations_list.dart';

import '../../../widgets/ocpt_reveal_test_doubles.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve, inside a dock-sized
/// box.
Widget _wrapInApp(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: SizedBox(width: 280, child: child)),
);

/// A set carrying nothing but a name, enough to be counted on a row.
OcptSet _set(String id) =>
    OcptSet(id: id, locationId: "l1", code: "", name: id, notes: "", sceneIds: const []);

/// A location with only the fields a row of the list reads.
OcptLocation _location({
  required String id,
  required String name,
  String city = "",
  OcptPermitStatus permitStatus = OcptPermitStatus.notNeeded,
  List<OcptSet> sets = const [],
}) => OcptLocation(
  id: id,
  name: name,
  colorIndex: 0,
  addressLine1: "",
  addressLine2: "",
  postalCode: "",
  city: city,
  region: "",
  country: "",
  latitude: null,
  longitude: null,
  contactPersonId: null,
  contactNotes: "",
  permitStatus: permitStatus,
  permitLabel: "",
  permitDate: null,
  permitAssetId: null,
  parkingNotes: "",
  powerNotes: "",
  facilitiesNotes: "",
  constraintsNotes: "",
  notes: "",
  sets: sets,
  photos: const [],
  permitDocument: null,
  availabilities: const [],
);

/// Run the tests of [OcptLocationsList].
void main() {
  /// Pumps the list over [locations].
  Future<void> pumpList(
    WidgetTester tester, {
    required List<OcptLocation> locations,
    String? selectedLocationId,
    String searchQuery = "",
    ValueChanged<String>? onLocationSelected,
  }) async {
    await tester.pumpWidget(
      _wrapInApp(
        OcptLocationsList(
          locations: locations,
          selectedLocationId: selectedLocationId,
          searchQuery: searchQuery,
          onLocationSelected: onLocationSelected ?? (locationId) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("a row reads its name, its city, its set count and its permit", (tester) async {
    await pumpList(
      tester,
      locations: [
        _location(
          id: "l1",
          name: "La maison des Pains",
          city: "Lyon",
          permitStatus: OcptPermitStatus.granted,
          sets: [_set("s1"), _set("s2")],
        ),
      ],
    );

    expect(find.text("La maison des Pains"), findsOneWidget);
    expect(find.text("Lyon · 2 sets"), findsOneWidget);
    expect(find.text("Permit granted"), findsOneWidget);
  });

  testWidgets("a location with no city reads its set count alone", (tester) async {
    await pumpList(
      tester,
      locations: [_location(id: "l1", name: "Le hangar")],
    );

    // No leading separator: it would read as a word missing rather than as an empty city.
    expect(find.text("0 sets"), findsOneWidget);
  });

  testWidgets("a location with no name yet reads as unnamed rather than blank", (tester) async {
    await pumpList(
      tester,
      locations: [_location(id: "l1", name: "")],
    );

    expect(find.text("Unnamed location"), findsOneWidget);
  });

  testWidgets("clicking a row selects it", (tester) async {
    String? selectedLocationId;

    await pumpList(
      tester,
      locations: [
        _location(id: "l1", name: "La maison des Pains"),
        _location(id: "l2", name: "Le hangar"),
      ],
      onLocationSelected: (locationId) => selectedLocationId = locationId,
    );

    await tester.tap(find.text("Le hangar"));
    await tester.pumpAndSettle();

    expect(selectedLocationId, "l2");
  });

  testWidgets("an empty catalogue shows the hint rather than a bare list", (tester) async {
    await pumpList(tester, locations: const []);

    expect(find.text("No location yet. Add the first place the film is shot in."), findsOneWidget);
  });

  testWidgets("a query finds a location by its city", (tester) async {
    await pumpList(
      tester,
      locations: [
        _location(id: "l1", name: "La maison des Pains", city: "Lyon"),
        _location(id: "l2", name: "Le hangar", city: "Paris"),
      ],
      searchQuery: "lyon",
    );

    expect(find.text("La maison des Pains"), findsOneWidget);
    expect(find.text("Le hangar"), findsNothing);
  });

  testWidgets("a query finds a location by one of its sets' names", (tester) async {
    await pumpList(
      tester,
      locations: [
        _location(id: "l1", name: "La maison des Pains", sets: [_set("Cuisine")]),
        _location(id: "l2", name: "Le hangar"),
      ],
      searchQuery: "cuisine",
    );

    expect(find.text("La maison des Pains"), findsOneWidget);
    expect(find.text("Le hangar"), findsNothing);
  });

  testWidgets("a query finds a location by its localized permit status", (tester) async {
    await pumpList(
      tester,
      locations: [
        _location(id: "l1", name: "La maison des Pains", permitStatus: OcptPermitStatus.granted),
        _location(id: "l2", name: "Le hangar", permitStatus: OcptPermitStatus.toRequest),
      ],
      searchQuery: "granted",
    );

    expect(find.text("La maison des Pains"), findsOneWidget);
    expect(find.text("Le hangar"), findsNothing);
  });

  testWidgets("a query matching nothing shows the no-match line, not the empty hint", (
    tester,
  ) async {
    await pumpList(
      tester,
      locations: [_location(id: "l1", name: "La maison des Pains")],
      searchQuery: "zzz",
    );

    expect(find.text('No match for "zzz".'), findsOneWidget);
    expect(find.text("No location yet. Add the first place the film is shot in."), findsNothing);
  });

  group("reveal", () {
    final rows = [
      for (var index = 0; index < 500; index++) _location(id: "l$index", name: "Place$index"),
    ];

    Future<void> Function(OcptObjectRevealRequest?) mounter(WidgetTester tester) =>
        (request) async => tester.pumpWidget(
          wrapInRevealHost(
            request,
            OcptLocationsList(
              locations: rows,
              selectedLocationId: null,
              searchQuery: "",
              onLocationSelected: (_) {},
            ),
          ),
        );

    testWidgets("brings the 400th of 500 locations into view, once", (tester) async {
      await expectRevealsFarRow(
        tester,
        pump: mounter(tester),
        tableName: "locations",
        rowId: "l399",
        rowFinder: () => find.text("Place399"),
      );
    });

    testWidgets("leaves a row in view where it is", (tester) async {
      await expectKeepsVisibleRow(
        tester,
        pump: mounter(tester),
        tableName: "locations",
        rowId: "l1",
      );
    });
  });
}
