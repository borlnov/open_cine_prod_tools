// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_conflict_reveal.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';

/// Run the tests of what the production mode selects for an object a conflict is about.
void main() {
  OcptProductionSelection? selectionOf(List<OcptPlaceStep> steps) =>
      ocptProductionSelectionOfConflict(
        OcptConflictGoToRequest(
          tableName: steps.last.tableName,
          rowId: steps.last.rowId,
          conflictId: 'c',
          steps: steps,
        ),
      );

  const milestone = OcptPlaceStep(tableName: 'milestones', rowId: 'm');
  const task = OcptPlaceStep(tableName: 'tasks', rowId: 't');

  test('a task and a milestone are selected themselves', () {
    expect(selectionOf(const [milestone, task]), const OcptProductionTaskSelection('t'));
    expect(selectionOf(const [milestone]), const OcptProductionMilestoneSelection('m'));
  });

  test('an assignment brings up its task', () {
    expect(
      selectionOf(const [task, OcptPlaceStep(tableName: 'task_assignees', rowId: 'a')]),
      const OcptProductionTaskSelection('t'),
    );
  });

  test('a deleted task brings up its milestone, and nothing when it had none', () {
    const deleted = OcptPlaceStep(tableName: 'tasks', rowId: 't', isDeleted: true);

    expect(selectionOf(const [milestone, deleted]), const OcptProductionMilestoneSelection('m'));
    expect(selectionOf(const [deleted]), isNull);
  });
}
