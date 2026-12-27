// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_left_dock.dart';

import '../../../../../asset_arrivals_test_doubles.dart';
import '../../../../../ocpt_result_expectations.dart';
import 'schedule_mode_scenarios_test_doubles.dart';

/// Run the tests of the schedule mode when the files of its pictures arrive from another device.
void main() {
  final harness = ScheduleScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  const sizes = [Size(390, 844), Size(1600, 1000)];

  /// Get the mode bloc of the mounted mode.
  OcptScheduleBloc modeBlocOf(WidgetTester tester) => tester
      .element(find.byType(OcptScheduleLeftDock, skipOffstage: false).first)
      .read<OcptScheduleBloc>();

  /// Say the files of [kinds] arrived, and let the mode read its data again.
  Future<void> arrive(
    WidgetTester tester,
    ArrivalsSyncManager sync,
    OcptScheduleBloc bloc,
    Set<OcptAssetKind> kinds,
  ) async {
    final before = bloc.state.reloadEpoch;
    sync.arrivals.add(kinds);
    await harness.pumpUntil(tester, () => bloc.state.reloadEpoch > before);
    expect(bloc.state.reloadEpoch, greaterThan(before));
  }

  for (final size in sizes) {
    final width = size.width.toInt();

    testWidgets('at $width px an arriving thumbnail keeps the day and the text being typed', (
      tester,
    ) async {
      final sync = registerArrivalsSyncManager();
      late String shotId;
      await tester.runAsync(() async {
        await harness.seedDay(DateTime(2027, 3, 8));
        shotId = (await harness.seedShots(1)).single;
        await harness.projectsManager.storyboardService
            .addPanelWithImage(
              database: harness.database,
              shotId: shotId,
              projectFilePath: harness.projectsManager.currentProject!.path,
              image: testOwnedImage(),
              label: 'frame',
            )
            .valueOrFail;
      });
      hideOwnedFiles(harness.tempDir);
      await harness.mount(tester, size: size);
      final tr = harness.trOf(tester);
      if (size == sizes.first) {
        await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      }
      final bloc = modeBlocOf(tester);
      await harness.tap(tester, harness.inLeftDock('D1'));
      await harness.openRightDock(tester);
      final field = harness.fieldHinted(tr.scheduleInspectorUnnamedSlot);
      await harness.type(tester, field, 'Cave');
      final dayId = bloc.state.selectedDayId;
      expect(bloc.state.storyboardThumbnailPathByShotId[shotId], isNull);

      restoreOwnedFiles(harness.tempDir);
      await arrive(tester, sync, bloc, {OcptAssetKind.storyboardPanelImage});

      expect(bloc.state.storyboardThumbnailPathByShotId[shotId], isNotNull);
      expect(bloc.state.selectedDayId, dayId);
      expect(find.widgetWithText(TextField, 'Cave'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('an arriving underlay or on-set photo reads nothing again', (tester) async {
    final sync = registerArrivalsSyncManager();
    await harness.mount(tester);
    final bloc = modeBlocOf(tester);
    final before = bloc.state.reloadEpoch;

    sync.arrivals.add({OcptAssetKind.floorPlanUnderlay, OcptAssetKind.onSetPhoto});
    await tester.pumpAndSettle();

    expect(bloc.state.reloadEpoch, before);
  });
}
