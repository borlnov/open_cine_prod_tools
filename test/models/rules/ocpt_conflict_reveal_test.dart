// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_conflict_reveal.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_conflict_reveal.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_conflict_tab.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_schedule_conflict_reveal.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

import '../../ui/pages/workspace/widgets/ocpt_conflicts_test_doubles.dart';

/// Build a request for the last of [steps], the objects on the way to it.
OcptConflictGoToRequest _request(List<OcptPlaceStep> steps) => OcptConflictGoToRequest(
  tableName: steps.last.tableName,
  rowId: steps.last.rowId,
  conflictId: 'c1',
  steps: steps,
);

/// Build the step of the object [rowId] of [tableName].
OcptPlaceStep _step(String tableName, String rowId, {bool isDeleted = false}) =>
    OcptPlaceStep(tableName: tableName, rowId: rowId, isDeleted: isDeleted);

/// Run the tests of what each mode selects to bring an object into view.
void main() {
  test('the episode of a request is the first episode step of its place', () {
    final request = _request([_step('screenplays', 'ep-2'), _step('scenes', 's1')]);

    expect(request.episodeId, 'ep-2');
    expect(_request([_step('scenes', 's1')]).episodeId, isNull);
  });

  test('a deleted or missing episode is never the episode to go to', () {
    expect(
      _request([_step('screenplays', 'ep-2', isDeleted: true), _step('scenes', 's1')]).episodeId,
      isNull,
    );
    expect(
      _request([
        const OcptPlaceStep(tableName: 'screenplays', rowId: 'ep-3', isMissing: true),
        _step('scenes', 's1'),
      ]).episodeId,
      isNull,
    );
  });

  test('a deleted or missing step is skipped, the object first', () {
    final request = _request([
      _step('scenes', 's1'),
      _step('shots', 'sh1', isDeleted: true),
      const OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'p1', isMissing: true),
    ]);

    expect([for (final step in request.liveStepsInnermostFirst) step.rowId], ['s1']);
  });

  test('the breakdown selects the nearest live scene among those it holds', () {
    final request = _request([_step('scenes', 's1'), _step('scene_breakdowns', 'sb1')]);

    expect(ocptBreakdownSceneIdOf(request, {'s1'}), 's1');
    expect(ocptBreakdownSceneIdOf(request, {'other'}), isNull);
  });

  test('the schedule selects the day, and the block on it, and tells the day view', () {
    final block = _request([_step('shooting_days', 'd1'), _step('shooting_day_blocks', 'b1')]);
    final slot = _request([
      _step('shooting_days', 'd1'),
      _step('shooting_slots', 'sl1', isDeleted: true),
    ]);
    final liveSlot = _request([_step('shooting_days', 'd1'), _step('shooting_slots', 'sl1')]);

    expect(
      ocptScheduleObjectTargetOf(block, {'d1'}),
      const OcptScheduleObjectTarget(dayId: 'd1', blockId: 'b1'),
    );
    expect(ocptScheduleObjectTargetOf(slot, {'d1'}), const OcptScheduleObjectTarget(dayId: 'd1'));
    expect(
      ocptScheduleObjectTargetOf(liveSlot, {'d1'}),
      const OcptScheduleObjectTarget(dayId: 'd1', isInDayView: true),
    );
    expect(ocptScheduleObjectTargetOf(block, {'d2'}), isNull);
  });

  test('the budget selects the nearest live object it can select', () {
    final line = _request([_step('budget_postes', 'p1'), _step('budget_lines', 'l1')]);
    final deleted = _request([
      _step('budget_postes', 'p1'),
      _step('budget_lines', 'l1', isDeleted: true),
    ]);

    expect(
      ocptBudgetObjectTargetOf(line),
      const OcptBudgetObjectTarget(kind: OcptBudgetObjectKind.line, id: 'l1'),
    );
    expect(
      ocptBudgetObjectTargetOf(deleted),
      const OcptBudgetObjectTarget(kind: OcptBudgetObjectKind.account, id: 'p1'),
    );
    expect(ocptBudgetObjectTargetOf(_request([_step('scenes', 's1')])), isNull);
  });

  test('the resources open the tab of the nearest live record, or only the tab', () {
    final position = _request([_step('people', 'p1'), _step('person_positions', 'pp1')]);
    final document = _request([_step('locations', 'l1'), _step('assets', 'a1')]);

    expect(ocptResourcesRevealOf(position)?.tab, OcptResourcesTab.people);
    expect(ocptResourcesRevealOf(position)?.recordId, 'p1');
    expect(ocptResourcesRevealOf(document)?.tab, OcptResourcesTab.locations);
    expect(ocptResourcesRevealOf(_request([_step('scenes', 's1')])), isNull);
    expect(
      ocptResourcesRevealOf(_request([_step('people', 'p1', isDeleted: true)]))?.recordId,
      isNull,
    );
  });

  test('a document is on the tab of what owns it', () {
    final places = {
      'assets/a1': OcptObjectPlace(
        tableName: 'assets',
        rowId: 'a1',
        steps: [_step('elements', 'e1'), _step('assets', 'a1')],
      ),
    };

    expect(ocptResourcesTabOfObject('assets', 'a1', places), OcptResourcesTab.elements);
    expect(ocptResourcesTabOfObject('assets', 'a2', places), isNull);
    expect(ocptResourcesTabOfObject('role_candidates', 'x', places), OcptResourcesTab.roles);
  });

  test('a receipt leads to its entry, and its dot to the view of the entries', () {
    final request = _request([
      _step('budget_postes', 'poste-1'),
      _step('budget_entries', 'entry-1'),
      _step('assets', 'asset-1'),
    ]);

    expect(ocptBudgetObjectTargetOf(request)?.kind, OcptBudgetObjectKind.entry);
    expect(ocptBudgetObjectTargetOf(request)?.id, 'entry-1');

    final cards = ocptFieldConflictCards([
      testFieldRow(
        table: 'assets',
        rowId: 'asset-1',
        column: 'label',
        mode: OcptWorkspaceMode.budget,
      ),
    ]);
    final places = {
      'assets/asset-1': OcptObjectPlace(
        tableName: 'assets',
        rowId: 'asset-1',
        steps: request.steps,
      ),
    };

    expect(ocptBudgetViewsInConflict(cards, places), {OcptBudgetView.expenses});
    expect(ocptBudgetViewsInConflict(cards), isEmpty);
  });
}
