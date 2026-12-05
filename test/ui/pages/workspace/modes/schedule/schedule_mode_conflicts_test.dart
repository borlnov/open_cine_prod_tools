// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_inspector.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import 'schedule_mode_scenarios_test_doubles.dart';

/// A day to shoot on.
final _shootingDate = DateTime(2026, 6);

/// Run the tests of what the schedule shows of the conflicts.
void main() {
  final harness = ScheduleScenarioHarness();
  late StubConflictsBloc conflicts;

  setUpAll(harness.setUpAll);
  setUp(() async {
    await harness.setUp();
    conflicts = StubConflictsBloc();
  });
  tearDown(() async {
    await conflicts.close();
    await harness.tearDown();
  });

  /// Build the place of the shooting day [dayId], of its slot `slot-1` and of its event `event-1`.
  Map<String, OcptObjectPlace> placesOf(String dayId, {bool isSlotDeleted = false}) {
    final day = OcptPlaceStep(tableName: 'shooting_days', rowId: dayId, number: 0);

    return {
      'shooting_days/$dayId': OcptObjectPlace(
        tableName: 'shooting_days',
        rowId: dayId,
        steps: [day],
      ),
      'shooting_slots/slot-1': OcptObjectPlace(
        tableName: 'shooting_slots',
        rowId: 'slot-1',
        steps: [
          day,
          OcptPlaceStep(tableName: 'shooting_slots', rowId: 'slot-1', isDeleted: isSlotDeleted),
        ],
      ),
    };
  }

  /// Build the open conflict about the weather note of the day [dayId].
  OcptConflictsState weatherConflict(String dayId, {bool isReadOnly = false}) => testConflictsState(
    isReadOnly: isReadOnly,
    places: placesOf(dayId),
    fieldRows: [
      testFieldRow(
        table: 'shooting_days',
        rowId: dayId,
        column: 'weatherNote',
        mode: OcptWorkspaceMode.schedule,
      ),
    ],
  );

  /// Build a request to bring the object [table]/[rowId] of the day [dayId] into view.
  OcptObjectRevealRequest request(
    String dayId, {
    String table = 'shooting_days',
    String? rowId,
    bool isSlotDeleted = false,
  }) => OcptObjectRevealRequest(
    request: OcptConflictGoToRequest(
      tableName: table,
      rowId: rowId ?? dayId,
      conflictId: 'c1',
      mode: OcptWorkspaceMode.schedule,
      steps:
          placesOf(dayId, isSlotDeleted: isSlotDeleted)['$table/${rowId ?? dayId}']?.steps ??
          [OcptPlaceStep(tableName: 'shooting_days', rowId: dayId)],
    ),
  );

  /// Mount the mode over the conflicts of the test.
  Future<void> mount(
    WidgetTester tester, {
    OcptObjectRevealRequest? reveal,
    Size size = const Size(1600, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      harness.wrap(
        BlocProvider<OcptConflictsBloc>.value(
          value: conflicts,
          child: OcptScheduleMode(objectRevealRequest: reveal),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Let the real event loop run until [work] is done, then settle the frames.
  Future<void> settle(WidgetTester tester, Future<Object?> work) async {
    var isDone = false;
    unawaited(work.whenComplete(() => isDone = true));
    await harness.pumpUntil(tester, () => isDone);
  }

  /// Count the dots of the open conflicts on screen.
  int dots() => find
      .descendant(of: find.byType(OcptConflictRowMark), matching: find.byType(Tooltip))
      .evaluate()
      .length;

  testWidgets('a conflict about a day marks it in the list', (tester) async {
    final dayId = await harness.seedDay(_shootingDate);
    await harness.seedDay(_shootingDate.add(const Duration(days: 1)));
    conflicts.seed(weatherConflict(dayId));
    await mount(tester);

    expect(dots(), 1);
  });

  testWidgets('what a slot holds marks its day, and a deleted slot too', (tester) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(
      testConflictsState(
        places: placesOf(dayId, isSlotDeleted: true),
        fieldRows: [
          testFieldRow(
            table: 'shooting_slots',
            rowId: 'slot-1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.schedule,
          ),
        ],
      ),
    );
    await mount(tester);

    expect(dots(), 1);
  });

  testWidgets('going to a day selects it, shows its group and tints its weather note', (
    tester,
  ) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(weatherConflict(dayId));
    await mount(tester, reveal: request(dayId));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    final field = harness.inspectorFields().first;
    final context = tester.element(field);
    expect(
      Theme.of(context).inputDecorationTheme.enabledBorder?.borderSide.color,
      ocptWarningColor(context),
    );
    expect(
      tester.element(find.byType(Scaffold)).read<OcptWorkspaceBloc>().state.revealRequest,
      isNull,
    );
  });

  testWidgets('going to a deleted slot selects its day', (tester) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(testConflictsState(places: placesOf(dayId, isSlotDeleted: true)));
    await mount(
      tester,
      reveal: request(dayId, table: 'shooting_slots', rowId: 'slot-1', isSlotDeleted: true),
    );

    expect(find.byType(OcptScheduleInspector), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('going to a day nobody holds is ignored', (tester) async {
    await harness.seedDay(_shootingDate);
    await mount(tester, reveal: request('gone'));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a read-only preview keeps the group and withholds the actions', (tester) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(weatherConflict(dayId, isReadOnly: true));
    await mount(tester, reveal: request(dayId));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);
  });

  testWidgets('a decision waits for what was typed, then the field shows the decided value', (
    tester,
  ) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(weatherConflict(dayId));
    await mount(tester, reveal: request(dayId));
    final field = harness.inspectorFields().first;

    await harness.type(tester, field, 'Typed just now');
    await tester.pump(const Duration(milliseconds: 300));
    expect((await harness.readSchedule()).daysById[dayId]!.weatherNote, isEmpty);

    await settle(tester, conflicts.flushPendingEdits());

    expect((await harness.readSchedule()).daysById[dayId]!.weatherNote, 'Typed just now');

    await harness.projectsManager.scheduleService
        .updateDay(
          database: harness.database,
          dayId: dayId,
          weatherNote: const Value('Decided note'),
        )
        .okOrFail;
    final bloc = tester.element(find.byType(OcptScheduleInspector)).read<OcptScheduleBloc>();
    await settle(tester, bloc.reload({OcptScheduleReloadScope.schedule}));

    expect(
      tester.widget<TextField>(harness.inspectorFields().first).controller!.text,
      'Decided note',
    );

    await tester.pump(const Duration(seconds: 3));
    expect((await harness.readSchedule()).daysById[dayId]!.weatherNote, 'Decided note');
  });

  testWidgets('narrow, the group still shows and nothing overflows', (tester) async {
    final dayId = await harness.seedDay(_shootingDate);
    conflicts.seed(weatherConflict(dayId));
    await mount(tester, size: const Size(700, 1000), reveal: request(dayId));

    expect(tester.takeException(), isNull);
  });
}
