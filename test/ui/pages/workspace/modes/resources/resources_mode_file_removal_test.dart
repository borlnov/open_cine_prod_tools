// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

import 'resources_mode_scenarios_test_doubles.dart';

/// Run the tests of the question asked before a photo or a document leaves a sheet.
void main() {
  final harness = ResourcesScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  Future<void> addAsset(
    String id,
    OcptAssetKind kind, {
    String? personId,
    String? locationId,
    String? elementId,
  }) => harness.database
      .into(harness.database.ocptAssetsTable)
      .insert(
        OcptAssetsTableCompanion.insert(
          id: id,
          kind: kind,
          path: "assets/$id/0123456789abcdef.jpg",
          addedAt: DateTime.utc(2026),
          personId: Value(personId),
          locationId: Value(locationId),
          elementId: Value(elementId),
        ),
      );

  Future<bool> isRemoved(String id) async => (await (harness.database.select(
    harness.database.ocptAssetsTable,
  )..where((table) => table.id.equals(id))).getSingle()).isDeleted;

  /// Ask to remove through [ask], expect the question [title] with [message], cancel it, then ask
  /// again and confirm, and expect the asset [id] to go only then.
  Future<void> expectAsked(
    WidgetTester tester, {
    required Future<void> Function() ask,
    required String id,
    required String title,
    required String message,
  }) async {
    final tr = harness.trOf(tester);

    await ask();
    expect(find.text(title), findsOneWidget);
    expect(find.text(message), findsOneWidget);
    expect(tester.widget<OcptConfirmDialog>(find.byType(OcptConfirmDialog)).isDestructive, isTrue);
    await harness.tap(tester, find.text(tr.resourcesDeleteConfirmCancelAction));
    expect(await isRemoved(id), isFalse);

    await ask();
    await harness.confirmDialog(tester, tr.resourcesRemoveConfirmAction);
    expect(await isRemoved(id), isTrue);
  }

  /// Remove the photo of the open sheet through the menu of its slot.
  Future<void> askPhotoSlot(WidgetTester tester, Tr tr, String slotTooltip) async {
    await harness.tap(tester, find.byTooltip(slotTooltip).first);
    await harness.tap(tester, find.text(tr.resourcesRemovePhotoAction));
  }

  testWidgets("removing a person's photo or release asks first", (tester) async {
    final personId = await harness.seedPerson("Alice");
    await addAsset("face", OcptAssetKind.personPhoto, personId: personId);
    await addAsset("release", OcptAssetKind.document, personId: personId);
    await (harness.database.update(harness.database.ocptPeopleTable)).write(
      const OcptPeopleTableCompanion(
        photoAssetId: Value("face"),
        imageRightsAssetId: Value("release"),
      ),
    );
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, harness.inList(find.textContaining("Alice")));

    await expectAsked(
      tester,
      ask: () => askPhotoSlot(tester, tr, tr.resourcesPhotoSlotTooltip),
      id: "face",
      title: tr.resourcesRemovePhotoConfirmTitle,
      message: tr.resourcesRemovePhotoConfirmMessage,
    );
    await expectAsked(
      tester,
      ask: () => harness.tapScrolled(tester, find.byTooltip(tr.resourcesRemoveDocumentTooltip)),
      id: "release",
      title: tr.resourcesRemoveDocumentConfirmTitle,
      message: tr.resourcesRemoveDocumentConfirmMessage,
    );
  });

  testWidgets("removing a scouting photo or a permit asks first", (tester) async {
    final locationId = await harness.seedLocation("Cave");
    await addAsset("view", OcptAssetKind.locationPhoto, locationId: locationId);
    await addAsset("permit", OcptAssetKind.document, locationId: locationId);
    await (harness.database.update(harness.database.ocptLocationsTable))
        .write(const OcptLocationsTableCompanion(permitAssetId: Value("permit")));
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.openTab(tester, tr.resourcesTabLocations);
    await harness.tap(tester, harness.inList(find.text("Cave")));

    await expectAsked(
      tester,
      ask: () => harness.tapScrolled(tester, find.byTooltip(tr.resourcesRemovePhotoTooltip)),
      id: "view",
      title: tr.resourcesRemovePhotoConfirmTitle,
      message: tr.resourcesRemovePhotoConfirmMessage,
    );
    await expectAsked(
      tester,
      ask: () => harness.tapScrolled(tester, find.byTooltip(tr.resourcesRemoveDocumentTooltip)),
      id: "permit",
      title: tr.resourcesRemoveDocumentConfirmTitle,
      message: tr.resourcesRemoveDocumentConfirmMessage,
    );
  });

  testWidgets("removing an element's photo asks first", (tester) async {
    final elementId = await harness.seedElement("Lamp");
    await addAsset("lamp", OcptAssetKind.elementPhoto, elementId: elementId);
    await (harness.database.update(harness.database.ocptElementsTable))
        .write(const OcptElementsTableCompanion(photoAssetId: Value("lamp")));
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.openTab(tester, tr.resourcesTabElements);
    await harness.tap(tester, find.textContaining("Lamp"));

    await expectAsked(
      tester,
      ask: () => askPhotoSlot(tester, tr, tr.resourcesPhotoSlotPhotoOnlyTooltip),
      id: "lamp",
      title: tr.resourcesRemovePhotoConfirmTitle,
      message: tr.resourcesRemovePhotoConfirmMessage,
    );
  });
}
