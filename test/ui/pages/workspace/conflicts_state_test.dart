// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

import 'widgets/ocpt_conflicts_test_doubles.dart';

/// Run the tests of what the state of the conflicts counts and looks up.
void main() {
  test('every open card of every mode is counted, the journal and the decided ones never', () {
    final state = testConflictsState(
      groups: [testConflictGroup()],
      fieldRows: [
        testFieldRow(),
        testFieldRow(id: 'second', column: 'sound'),
        testFieldRow(
          id: 'decided',
          column: 'notes',
          decisions: [testFieldDecision(conflictId: 'decided')],
        ),
        testFieldRow(
          id: 'person',
          table: 'people',
          rowId: 'p1',
          column: 'notes',
          mode: OcptWorkspaceMode.resources,
        ),
        testFieldRow(id: 'free', table: 'project_dictionary_words', rowId: 'w', mode: null),
      ],
      journal: [testFieldRow(id: 'j', kind: OcptSyncConflictKind.fieldJournal)],
    );

    expect(state.openCount, 5);
    expect(state.openCountOf(OcptWorkspaceMode.screenplay), 1);
    expect(state.openCountOf(OcptWorkspaceMode.shotList), 2);
    expect(state.openCountOf(OcptWorkspaceMode.resources), 1);
    expect(state.openCountOf(OcptWorkspaceMode.budget), 0);
    expect(state.modesWithOpenConflicts, {
      OcptWorkspaceMode.screenplay,
      OcptWorkspaceMode.shotList,
      OcptWorkspaceMode.resources,
    });
    expect(state.resolvedFieldCards, hasLength(1));
  });

  test('the open cards of an object and of a column are looked up from an index', () {
    final state = testConflictsState(
      fieldRows: [
        testFieldRow(),
        testFieldRow(id: 'second', column: 'sound'),
      ],
    );

    expect(state.openFor('shots', 'shot-1'), hasLength(2));
    expect(state.openFor('shots', 'shot-1', 'sound'), hasLength(1));
    expect(state.openFor('shots', 'shot-1', 'lens'), isEmpty);
    expect(state.openFor('shots', 'nobody'), isEmpty);
    expect(identical(state.openFor('shots', 'shot-1'), state.openFor('shots', 'shot-1')), isTrue);
  });
}
