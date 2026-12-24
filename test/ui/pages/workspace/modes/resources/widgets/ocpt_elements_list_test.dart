// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_elements_list.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../widgets/ocpt_reveal_test_doubles.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve, inside a dock-sized
/// box.
Widget _wrapInApp(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: SizedBox(width: 280, child: child)),
);

/// An element with only the fields a row of the list reads.
OcptElement _element({
  required String id,
  required String name,
  OcptElementCategory category = OcptElementCategory.prop,
  String subCategory = "",
  String code = "",
  String quantity = "",
  OcptElementSourceKind sourceKind = OcptElementSourceKind.owned,
  bool isSecured = false,
  bool isReadyForShoot = false,
  bool isReturned = false,
  DateTime? returnDate,
  int? returnMinute,
}) => OcptElement(
  status: OcptElementStatus.toFind,
  id: id,
  category: category,
  subCategory: subCategory,
  name: name,
  code: code,
  quantity: quantity,
  sourceKind: sourceKind,
  ownerPersonId: null,
  ownerNotes: "",
  broughtByPersonId: null,
  storageNotes: "",
  isSecured: isSecured,
  isReadyForShoot: isReadyForShoot,
  isReturned: isReturned,
  returnDate: returnDate,
  returnMinute: returnMinute,
  cost: null,
  purposeNotes: "",
  notes: "",
  photoAssetId: null,
  photo: null,
  sceneLinks: const [],
  roleLinks: const [],
);

/// Run the tests of [OcptElementsList].
void main() {
  /// Pumps the list over [elements].
  Future<Tr> pumpList(
    WidgetTester tester,
    List<OcptElement> elements, {
    String? selectedElementId,
    String searchQuery = "",
    ValueChanged<String>? onElementSelected,
    DateTime Function()? clock,
  }) async {
    await tester.pumpWidget(
      _wrapInApp(
        OcptElementsList(
          elements: elements,
          selectedElementId: selectedElementId,
          searchQuery: searchQuery,
          onElementSelected: onElementSelected ?? (elementId) {},
          clock: clock ?? DateTime.now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    return Tr.of(tester.element(find.byType(OcptElementsList)));
  }

  testWidgets("an empty catalogue reads as an invitation rather than as a blank panel", (
    tester,
  ) async {
    final tr = await pumpList(tester, const []);

    expect(find.text(tr.resourcesElementsEmptyHint), findsOneWidget);
  });

  testWidgets("the rows are grouped under a heading per category, empty ones left out", (
    tester,
  ) async {
    final tr = await pumpList(tester, [
      _element(id: "e1", name: "Vélo de Léa", category: OcptElementCategory.vehicle),
      _element(id: "e2", name: "Valise"),
      _element(id: "e3", name: "Lampe torche"),
    ]);

    expect(find.text(tr.resourcesElementCategoryProp.toUpperCase()), findsOneWidget);
    expect(find.text(tr.resourcesElementCategoryVehicle.toUpperCase()), findsOneWidget);
    // A heading over nothing would claim a department the production doesn't have.
    expect(find.text(tr.resourcesElementCategoryCostume.toUpperCase()), findsNothing);

    // The enum's own order decides the headings' order, whatever order the catalogue is stored in.
    final propHeading = tester.getTopLeft(find.text(tr.resourcesElementCategoryProp.toUpperCase()));
    final vehicleHeading = tester.getTopLeft(
      find.text(tr.resourcesElementCategoryVehicle.toUpperCase()),
    );
    expect(propHeading.dy, lessThan(vehicleHeading.dy));
  });

  testWidgets("a row says how many are needed and where the element comes from", (tester) async {
    final tr = await pumpList(tester, [
      _element(
        id: "e1",
        name: "Verres",
        subCategory: "Vaisselle",
        quantity: "×6",
        sourceKind: OcptElementSourceKind.borrowed,
      ),
    ]);

    expect(find.text("Vaisselle · ×6 · ${tr.resourcesElementSourceBorrowed}"), findsOneWidget);
  });

  testWidgets("the tracking column reads the last flag ticked, not the first", (tester) async {
    final tr = await pumpList(tester, [
      _element(id: "e1", name: "À trouver"),
      _element(id: "e2", name: "Trouvé", isSecured: true),
      _element(id: "e3", name: "Prêt", isSecured: true, isReadyForShoot: true),
      _element(id: "e4", name: "Rendu", isSecured: true, isReadyForShoot: true, isReturned: true),
    ]);

    expect(find.text(tr.resourcesElementTrackingToSecure), findsOneWidget);
    expect(find.text(tr.resourcesElementTrackingSecured), findsOneWidget);
    expect(find.text(tr.resourcesElementTrackingReady), findsOneWidget);
    expect(find.text(tr.resourcesElementTrackingReturned), findsOneWidget);
  });

  testWidgets("an element with no name yet still has a row to click", (tester) async {
    String? selectedElementId;
    final tr = await pumpList(tester, [
      _element(id: "e1", name: ""),
    ], onElementSelected: (elementId) => selectedElementId = elementId);

    expect(find.text(tr.resourcesElementUnnamed), findsOneWidget);

    await tester.tap(find.text(tr.resourcesElementUnnamed));
    await tester.pumpAndSettle();

    expect(selectedElementId, "e1");
  });

  testWidgets("a query finds an element by its code", (tester) async {
    await pumpList(tester, [
      _element(id: "e1", name: "Verres", code: "PR-01"),
      _element(id: "e2", name: "Lampe torche", code: "PR-02"),
    ], searchQuery: "pr-01");

    expect(find.text("Verres"), findsOneWidget);
    expect(find.text("Lampe torche"), findsNothing);
  });

  testWidgets("a query finds an element by its localized category, dropping the other heading", (
    tester,
  ) async {
    final tr = await pumpList(tester, [
      _element(id: "e1", name: "Vélo de Léa", category: OcptElementCategory.vehicle),
      _element(id: "e2", name: "Valise"),
    ], searchQuery: "vehicle");

    expect(find.text("Vélo de Léa"), findsOneWidget);
    expect(find.text("Valise"), findsNothing);
    expect(find.text(tr.resourcesElementCategoryVehicle.toUpperCase()), findsOneWidget);
    // The prop category held nothing once filtered: its heading drops along with its rows.
    expect(find.text(tr.resourcesElementCategoryProp.toUpperCase()), findsNothing);
  });

  testWidgets("a query finds an element by its localized tracking status", (tester) async {
    // "Secured" (`resourcesElementTrackingSecured`) in the `en_GB` locale these tests run under.
    await pumpList(tester, [
      _element(id: "e1", name: "Verres", isSecured: true),
      _element(id: "e2", name: "Lampe torche"),
    ], searchQuery: "secured");

    expect(find.text("Verres"), findsOneWidget);
    expect(find.text("Lampe torche"), findsNothing);
  });

  testWidgets("a query matching nothing shows the no-match line, not the empty hint", (
    tester,
  ) async {
    final tr = await pumpList(tester, [_element(id: "e1", name: "Verres")], searchQuery: "zzz");

    expect(find.text(tr.resourcesSearchNoMatchHint("zzz")), findsOneWidget);
    expect(find.text(tr.resourcesElementsEmptyHint), findsNothing);
  });

  group("returns", () {
    final day = DateTime(2026, 3, 12);

    OcptElement rented(
      String id,
      String name, {
      int? minute,
      DateTime? date,
      bool isReturned = false,
    }) => _element(
      id: id,
      name: name,
      sourceKind: OcptElementSourceKind.rented,
      returnDate: date ?? day,
      returnMinute: minute,
      isReturned: isReturned,
    );

    Color? colorOf(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    testWidgets("the mark replaces the tracking word, and turns red at the minute", (tester) async {
      var now = DateTime(2026, 3, 12, 17, 59, 30);
      final tr = await pumpList(tester, [rented("e1", "Alexa", minute: 18 * 60)], clock: () => now);
      final context = tester.element(find.byType(OcptElementsList));

      expect(find.text(tr.resourcesElementReturnBy("18:00")), findsOneWidget);
      expect(find.text(tr.resourcesElementTrackingToSecure), findsNothing);
      expect(colorOf(tester, tr.resourcesElementReturnBy("18:00")), ocptWarningColor(context));

      now = DateTime(2026, 3, 12, 18);
      await tester.pump(const Duration(seconds: 30));

      expect(find.text(tr.resourcesElementReturnBy("18:00")), findsNothing);
      expect(
        colorOf(tester, tr.resourcesElementReturnOverdue),
        Theme.of(context).colorScheme.error,
      );
    });

    testWidgets("with no hour it is amber all day and red the next day", (tester) async {
      var now = DateTime(2026, 3, 12, 23, 59);
      final tr = await pumpList(tester, [rented("e1", "Alexa")], clock: () => now);

      expect(find.text(tr.resourcesElementReturnToday), findsOneWidget);

      now = DateTime(2026, 3, 13);
      await tester.pump(const Duration(minutes: 1));

      expect(find.text(tr.resourcesElementReturnOverdue), findsOneWidget);
    });

    testWidgets("a later, returned or owned element keeps its tracking word", (tester) async {
      final tr = await pumpList(tester, [
        rented("e1", "Later", date: DateTime(2026, 3, 13)),
        rented("e2", "Back", isReturned: true),
        _element(id: "e3", name: "Ours", returnDate: day),
      ], clock: () => DateTime(2026, 3, 12, 12));

      expect(find.text(tr.resourcesElementReturnToday), findsNothing);
      expect(find.text(tr.resourcesElementReturnOverdue), findsNothing);
      expect(find.text(tr.resourcesElementTrackingToSecure), findsNWidgets(2));
      expect(find.text(tr.resourcesElementTrackingReturned), findsOneWidget);
    });

    testWidgets("the search finds the words of the mark", (tester) async {
      await pumpList(
        tester,
        [rented("e1", "Alexa"), rented("e2", "Lamp", date: DateTime(2026, 3, 11))],
        searchQuery: "overdue",
        clock: () => DateTime(2026, 3, 12, 12),
      );

      expect(find.text("Lamp"), findsOneWidget);
      expect(find.text("Alexa"), findsNothing);
    });

    testWidgets("two elements of one name keep a mark each", (tester) async {
      final tr = await pumpList(tester, [
        rented("e1", "Alexa", minute: 18 * 60),
        rented("e2", "Alexa", date: DateTime(2026, 3, 11)),
      ], clock: () => DateTime(2026, 3, 12, 12));

      expect(find.text(tr.resourcesElementReturnBy("18:00")), findsOneWidget);
      expect(find.text(tr.resourcesElementReturnOverdue), findsOneWidget);
    });
  });

  group("reveal", () {
    final rows = [
      for (var index = 0; index < 500; index++) _element(id: "e$index", name: "Thing$index"),
    ];

    Future<void> Function(OcptObjectRevealRequest?) mounter(WidgetTester tester) =>
        (request) async => tester.pumpWidget(
          wrapInRevealHost(
            request,
            OcptElementsList(
              elements: rows,
              selectedElementId: null,
              searchQuery: "",
              onElementSelected: (_) {},
            ),
          ),
        );

    testWidgets("brings the 400th of 500 elements into view, once", (tester) async {
      await expectRevealsFarRow(
        tester,
        pump: mounter(tester),
        tableName: "elements",
        rowId: "e399",
        rowFinder: () => find.text("Thing399"),
      );
    });

    testWidgets("leaves a row in view where it is", (tester) async {
      await expectKeepsVisibleRow(
        tester,
        pump: mounter(tester),
        tableName: "elements",
        rowId: "e1",
      );
    });
  });
}
