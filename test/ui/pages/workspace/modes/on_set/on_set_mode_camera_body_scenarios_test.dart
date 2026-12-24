// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_camera_body_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the scenarios of the body of a camera and of what has to go back, on a phone.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Create a rented element called [name], returning its id.
  Future<String> seedElement(
    String name, {
    OcptElementCategory category = OcptElementCategory.camera,
    DateTime? returnDate,
    int? returnMinute,
  }) async {
    final id = await harness.projectsManager.elementsService
        .createElement(
          database: harness.database,
          name: name,
          category: category,
          sourceKind: OcptElementSourceKind.rented,
        )
        .valueOrFail;
    if (returnDate != null) {
      await harness.projectsManager.elementsService
          .updateElement(
            database: harness.database,
            elementId: id,
            returnDate: Value(returnDate),
            returnMinute: Value(returnMinute),
          )
          .okOrFail;
    }

    return id;
  }

  /// Seed a day of one shot being shot with one take whose camera has [body], then mount the mode
  /// as [role].
  Future<void> open(
    WidgetTester tester, {
    OcptOnSetRole role = OcptOnSetRole.cinematographer,
    String? body,
    bool isPreviewed = false,
    Size size = const Size(390, 844),
  }) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
    if (body != null) {
      final media = await harness.projectsManager.onSetMediaService
          .loadMedia(database: harness.database)
          .valueOrFail;
      await harness.projectsManager.onSetMediaService
          .setCameraBody(
            database: harness.database,
            takeId: takeId,
            deviceId: media.camerasOf(takeId).single.id,
            elementId: body,
          )
          .okOrFail;
    }
    if (isPreviewed) {
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      await tester.runAsync(() => harness.projectsManager.previewVersion(version!.id));
    }
    await harness.mount(tester, size: size);
  }

  /// Get the names listed by the dialog, from the top.
  List<String> listed(WidgetTester tester) => [
    for (final row in tester.widgetList<OcptOnSetListRow>(
      find.descendant(
        of: find.byType(OcptOnSetCameraBodyDialog),
        matching: find.byType(OcptOnSetListRow),
      ),
    ))
      (row.title as Text).data!,
  ];

  testWidgets('lists the used body first, then by name, and mounts the one touched', (
    tester,
  ) async {
    final used = await seedElement('Zulu');
    await seedElement('Bravo');
    await seedElement('Alpha');
    await seedElement('Lamp', category: OcptElementCategory.prop);
    await open(tester, body: used);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text('Zulu'));
    expect(listed(tester), ['Zulu', 'Alpha', 'Bravo', tr.onSetCameraBodyNone]);
    await harness.tap(tester, find.text('Bravo'));
    await harness.pumpUntil(tester, () => find.text('Bravo').evaluate().isNotEmpty);

    expect(find.byType(OcptOnSetCameraBodyDialog), findsNothing);
    expect(find.text('Bravo'), findsOneWidget);
  });

  testWidgets('takes the body off, then names a new one', (tester) async {
    final used = await seedElement('Zulu');
    await open(tester, body: used);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text('Zulu'));
    await harness.tap(tester, find.text(tr.onSetCameraBodyNone));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStripBodyEmpty).evaluate().isNotEmpty);

    await harness.tap(tester, find.text(tr.onSetStripBodyEmpty));
    await tester.enterText(find.byType(TextField), 'Venice');
    await tester.pump();
    await tester.tap(find.text(tr.onSetSaveAction));
    await harness.pumpUntil(tester, () => find.text('Venice').evaluate().isNotEmpty);

    expect(find.text('Venice'), findsOneWidget);
  });

  testWidgets('shows a body gone from the catalogue as none', (tester) async {
    final used = await seedElement('Zulu');
    await harness.projectsManager.elementsService
        .deleteElement(database: harness.database, elementId: used)
        .okOrFail;
    await open(tester, body: used);

    expect(find.text(harness.trOf(tester).onSetStripBodyEmpty), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers the body in the menu of the camera and names it on the card', (tester) async {
    final used = await seedElement('Zulu');
    await open(tester, body: used);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.textContaining('A001'));
    expect(
      find.descendant(of: find.byType(OcptOnSetDeviceCard), matching: find.textContaining('Zulu')),
      findsOneWidget,
    );
    await harness.tap(tester, find.byTooltip(tr.onSetDeviceMenuTooltip));
    await harness.tap(tester, find.text(tr.onSetDeviceMenuCameraBody));

    expect(find.byType(OcptOnSetCameraBodyDialog), findsOneWidget);
  });

  testWidgets('shows the body under a preview, with nothing to touch', (tester) async {
    final used = await seedElement('Zulu');
    await open(tester, body: used, isPreviewed: true);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetPickAnotherShot));
    await harness.tap(tester, find.text('08:00'));

    expect(find.text('Zulu'), findsOneWidget);
    final strip = tester.widget<OcptOnSetDeviceStrip>(find.byType(OcptOnSetDeviceStrip));
    expect(strip.onCameraBodyRequested, isNull);
    await harness.tap(tester, find.text('Zulu'));
    expect(find.byType(OcptOnSetCameraBodyDialog), findsNothing);
  });

  testWidgets('lists what goes back today or is overdue for production, every category', (
    tester,
  ) async {
    final today = DateTime.now();
    await seedElement(
      'Crane',
      category: OcptElementCategory.prop,
      returnDate: DateTime(today.year, today.month, today.day - 1),
    );
    await seedElement('Alexa', returnDate: DateTime(today.year, today.month, today.day));
    await seedElement('Later', returnDate: DateTime(today.year + 1));
    await open(tester, role: OcptOnSetRole.production);
    final tr = Tr.current;

    expect(find.text(tr.onSetProdReturnTitle), findsOneWidget);
    expect(find.text('Crane'), findsOneWidget);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    expect(
      find.text(
        ' · ${DateFormat.MMMd('en_GB').format(yesterday)} · ${tr.onSetStripBodyReturnOverdue}',
      ),
      findsOneWidget,
    );
    expect(find.text('Alexa'), findsOneWidget);
    expect(find.text('Later'), findsNothing);
  });

  testWidgets('keeps a return readable on a narrow screen with large text', (tester) async {
    final today = DateTime.now();
    final date = DateTime(today.year, today.month, today.day - 1);
    await seedElement(
      'Arri Alexa Mini LF with its full accessory set',
      returnDate: date,
      returnMinute: 18 * 60,
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // The toolbar above the body has its own width to answer for: only what the body raises counts.
    final errors = <String>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.toString());
    final ending = find.text(
      ' · ${DateFormat.MMMd('en_GB').format(date)} · 18:00 · return overdue',
    );
    try {
      await open(tester, role: OcptOnSetRole.production, size: const Size(360, 844));
    } finally {
      FlutterError.onError = previousOnError;
    }
    await tester.ensureVisible(ending);
    await tester.pumpAndSettle();

    expect(errors.where((error) => error.contains('ocpt_on_set_production_body')), isEmpty);
    expect(tester.getRect(ending).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(ending).right, lessThanOrEqualTo(360));
    expect(tester.renderObject<RenderParagraph>(ending).didExceedMaxLines, isFalse);
  });

  testWidgets('has no section of returns while nothing has to go back', (tester) async {
    await seedElement('Alexa');
    await open(tester, role: OcptOnSetRole.production);

    expect(find.text(harness.trOf(tester).onSetProdReturnTitle), findsNothing);
  });
}
