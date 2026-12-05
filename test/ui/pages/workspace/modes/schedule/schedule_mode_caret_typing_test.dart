// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_inspector.dart';

import '../../widgets/ocpt_caret_typing_test_doubles.dart';
import 'schedule_mode_scenarios_test_doubles.dart';

/// Run the tests of typing in a long text of the schedule while another device writes it.
void main() {
  final harness = ScheduleScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a day whose weather note is the long text under test.
  Future<CaretTypingHooks> prepare(WidgetTester tester) async {
    final dayId = await harness.seedDay(DateTime(2026, 8, 4));
    await harness.mount(tester);
    await harness.openRightDock(tester);
    final bloc = BlocProvider.of<OcptScheduleBloc>(
      tester.element(find.byType(OcptScheduleInspector)),
    );

    return caretHooksOf(
      tester: tester,
      database: harness.database,
      field: harness.inspectorFields().first,
      table: 'shooting_days',
      rowId: dayId,
      sqlColumn: 'weather_note',
      dartColumn: 'weatherNote',
      reload: () => bloc.reload({OcptScheduleReloadScope.schedule}),
      flushAll: bloc.flushAllPendingWrites,
      pumpUntil: harness.pumpUntil,
    );
  }

  testWidgets('a text another device wrote while nobody typed keeps the caret and the keystrokes', (
    tester,
  ) async {
    await expectConflictFreeTyping(tester, await prepare(tester));
  });

  testWidgets(
    'a text another device wrote over a typed one leaves it, the caret and the conflict',
    (tester) async {
      await expectConflictingTyping(tester, await prepare(tester));
    },
  );
}
