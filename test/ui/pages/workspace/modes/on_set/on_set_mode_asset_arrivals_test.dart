// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

import '../../../../../asset_arrivals_test_doubles.dart';
import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the tests of the on-set mode when the files of its pictures arrive from another device.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  const sizes = [Size(390, 844), Size(1400, 900)];

  /// Get the mode bloc of the mounted mode.
  OcptOnSetBloc modeBlocOf(WidgetTester tester) => tester
      .element(find.descendant(of: find.byType(OcptOnSetMode), matching: find.byType(Text)).first)
      .read<OcptOnSetBloc>();

  /// Say the files of [kinds] arrived, and let the mode read its data again.
  Future<void> arrive(
    WidgetTester tester,
    ArrivalsSyncManager sync,
    Set<OcptAssetKind> kinds,
  ) async {
    final before = modeBlocOf(tester).state.reloadEpoch;
    sync.arrivals.add(kinds);
    await harness.pumpUntil(tester, () => modeBlocOf(tester).state.reloadEpoch > before);
    expect(modeBlocOf(tester).state.reloadEpoch, greaterThan(before));
  }

  /// Seed a day whose shot being shot has a take and [panels] panels holding a picture of their
  /// own, then mount the mode on [size].
  Future<void> open(WidgetTester tester, Size size, {int panels = 2}) async {
    await tester.runAsync(() async {
      final shotIds = await harness.seedShots(2);
      final dayId = await harness.seedDayWithShots(_day, shotIds);
      await harness.designate(dayId, shotIds.first);
      await harness.seedTake(dayId, shotIds.first);
      for (var rank = 0; rank < panels; rank++) {
        await harness.projectsManager.storyboardService
            .addPanelWithImage(
              database: harness.database,
              shotId: shotIds.first,
              projectFilePath: harness.projectsManager.currentProject!.path,
              image: testOwnedImage(size: 32 + rank),
              label: 'frame',
            )
            .valueOrFail;
      }
    });
    hideOwnedFiles(harness.tempDir);
    await harness.mount(tester, size: size);
  }

  for (final size in sizes) {
    final width = size.width.toInt();

    testWidgets('at $width px an arriving frame leaves the storyboard on its page', (tester) async {
      final sync = registerArrivalsSyncManager();
      await harness.propertiesManager.onSetRole.store(OcptOnSetRole.cinematographer);
      await open(tester, size);
      final tr = harness.trOf(tester);
      final pictures = find.descendant(
        of: find.byType(OcptOnSetStoryboardStrip),
        matching: find.byType(OcptReferencedImage),
      );
      await harness.tap(tester, pictures.first);
      await harness.tap(tester, find.byTooltip(tr.storyboardPagerNext));
      final code = (await tester.runAsync(harness.readShots))!.first.code;
      final title = find.text(tr.onSetStoryboardTitle(code, 2, 2));
      expect(title, findsOneWidget);

      restoreOwnedFiles(harness.tempDir);
      await arrive(tester, sync, {OcptAssetKind.storyboardPanelImage});

      expect(title, findsOneWidget);
      final state = modeBlocOf(tester).state;
      expect(
        state.storyboardPanelsByShotId.values
            .expand((panels) => panels)
            .every((panel) => panel.imageFiles!.isImageOnDevice),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width px an arriving file keeps the note being typed', (tester) async {
      final sync = registerArrivalsSyncManager();
      await open(tester, size);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetNotesAdd));
      // The field of the lists only opens the one the note is typed in.
      await harness.tap(tester, find.text(tr.onSetNotesFieldHint));
      final field = find.descendant(
        of: find.byType(OcptOnSetNotesSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'half a no');
      await tester.pump();

      await arrive(tester, sync, {OcptAssetKind.floorPlanUnderlay});

      expect(find.widgetWithText(TextField, 'half a no'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an on-set photo arriving reads nothing again', (tester) async {
    final sync = registerArrivalsSyncManager();
    await open(tester, sizes.first);
    final before = modeBlocOf(tester).state.reloadEpoch;

    sync.arrivals.add({OcptAssetKind.onSetPhoto});
    await tester.pumpAndSettle();

    expect(modeBlocOf(tester).state.reloadEpoch, before);
  });
}
