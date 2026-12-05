// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// The place of the annotation `ann-1` of the panel `panel-1` of the shot `shot-1`.
const _annotationPlace = OcptObjectPlace(
  tableName: 'storyboard_annotations',
  rowId: 'ann-1',
  steps: [
    OcptPlaceStep(tableName: 'scenes', rowId: 'scene-1', text: '12'),
    OcptPlaceStep(tableName: 'shots', rowId: 'shot-1', text: '12/1'),
    OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'panel-1', number: 0),
    OcptPlaceStep(tableName: 'storyboard_annotations', rowId: 'ann-1', text: 'Dolly in'),
  ],
);

/// Run the tests of the marks, the group and the tint a mode mounts.
void main() {
  /// Mount [child] over a stub bloc seeded with [state], [width] wide.
  Future<StubConflictsBloc> pump(
    WidgetTester tester,
    Widget child,
    OcptConflictsState state, {
    double width = 420,
  }) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(state);
    await tester.pumpWidget(wrapWithConflicts(child, bloc: bloc, width: width));
    await tester.pump();

    return bloc;
  }

  testWidgets('a row mark counts what the object holds in the mode, not what it does not', (
    tester,
  ) async {
    final state = testConflictsState(
      places: const {'storyboard_annotations/ann-1': _annotationPlace},
      fieldRows: [
        testFieldRow(table: 'storyboard_annotations', rowId: 'ann-1', column: 'text'),
        testFieldRow(id: 'screen', table: 'scenes', rowId: 'scene-1', column: 'heading'),
      ],
    );
    await pump(
      tester,
      const Column(
        children: [
          OcptConflictRowMark(
            key: Key('shot'),
            tableName: 'shots',
            rowId: 'shot-1',
            mode: OcptWorkspaceMode.shotList,
          ),
          OcptConflictRowMark(key: Key('own'), tableName: 'shots', rowId: 'shot-1'),
          OcptConflictRowMark(
            key: Key('none'),
            tableName: 'shots',
            rowId: 'shot-2',
            mode: OcptWorkspaceMode.shotList,
          ),
        ],
      ),
      state,
    );

    expect(
      find.descendant(of: find.byKey(const Key('shot')), matching: find.byType(Tooltip)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('own')), matching: find.byType(Tooltip)),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byKey(const Key('none')), matching: find.byType(Tooltip)),
      findsNothing,
    );
  });

  testWidgets('a deleted panel marks its shot, and its card stays out of the shot group', (
    tester,
  ) async {
    final state = testConflictsState(
      places: const {
        'storyboard_panels/panel-1': OcptObjectPlace(
          tableName: 'storyboard_panels',
          rowId: 'panel-1',
          steps: [
            OcptPlaceStep(tableName: 'shots', rowId: 'shot-1', text: '12/1'),
            OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'panel-1', isDeleted: true),
          ],
        ),
      },
      fieldRows: [
        testFieldRow(
          table: 'storyboard_panels',
          rowId: 'panel-1',
          kind: OcptSyncConflictKind.editVersusDelete,
        ),
      ],
    );
    await pump(
      tester,
      const SingleChildScrollView(
        child: Column(
          children: [
            OcptConflictRowMark(
              tableName: 'shots',
              rowId: 'shot-1',
              mode: OcptWorkspaceMode.shotList,
            ),
            OcptConflictRowMark(
              tableName: 'storyboard_panels',
              rowId: 'panel-1',
              mode: OcptWorkspaceMode.shotList,
            ),
            OcptConflictInspectorGroup(
              tableName: 'shots',
              rowId: 'shot-1',
              mode: OcptWorkspaceMode.shotList,
            ),
          ],
        ),
      ),
      state,
    );

    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.textContaining('conflict on this object'), findsNothing);
  });

  testWidgets('the group of an object also holds what it contains, with where it is', (
    tester,
  ) async {
    final state = testConflictsState(
      places: const {'storyboard_annotations/ann-1': _annotationPlace},
      fieldRows: [
        testFieldRow(table: 'storyboard_annotations', rowId: 'ann-1', column: 'text'),
        testFieldRow(id: 'own', column: 'sound'),
      ],
    );
    await pump(
      tester,
      const SingleChildScrollView(
        child: OcptConflictInspectorGroup(
          tableName: 'shots',
          rowId: 'shot-1',
          mode: OcptWorkspaceMode.shotList,
        ),
      ),
      state,
    );

    expect(find.text('2 conflicts on this object or what it holds'), findsOneWidget);
    expect(find.textContaining('Dolly in'), findsOneWidget);
  });

  testWidgets('the tint turns the label of a field in conflict to the warning colour', (
    tester,
  ) async {
    final state = testConflictsState(fieldRows: [testFieldRow()]);
    await pump(
      tester,
      const Column(
        children: [
          OcptConflictFieldTint(
            tableName: 'shots',
            rowId: 'shot-1',
            columnName: 'framing',
            child: TextField(
              key: Key('framing'),
              decoration: InputDecoration(labelText: 'Framing'),
            ),
          ),
          OcptConflictFieldTint(
            tableName: 'shots',
            rowId: 'shot-1',
            columnName: 'sound',
            child: TextField(
              key: Key('sound'),
              decoration: InputDecoration(labelText: 'Sound'),
            ),
          ),
        ],
      ),
      state,
    );
    final warning = ocptWarningColor(tester.element(find.byKey(const Key('framing'))));

    Color? labelColor(String key) => tester
        .widget<InputDecorator>(
          find.descendant(of: find.byKey(Key(key)), matching: find.byType(InputDecorator)),
        )
        .decoration
        .labelStyle
        ?.color;
    TextStyle? resolved(String key) =>
        Theme.of(tester.element(find.byKey(Key(key)))).inputDecorationTheme.labelStyle;

    expect(resolved('framing')?.color, warning);
    expect(resolved('sound')?.color, isNot(warning));
    expect(labelColor('sound'), isNot(warning));
  });
}
