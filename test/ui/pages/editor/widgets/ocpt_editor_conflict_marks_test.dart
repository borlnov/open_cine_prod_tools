// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/ocpt_editor_search_text_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_inspector_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_scene_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_popover.dart';

import '../../workspace/widgets/ocpt_conflicts_test_doubles.dart';

/// A source range every hand-built heading shares: the panels never look at it.
const _range = FountainSourceRange(startLine: 0, endLine: 0, startOffset: 0, endOffset: 0);

/// The heading of the scenes listed.
const _heading = FountainSceneHeading(
  sourceRange: _range,
  rawText: 'INT. GARAGE - NIGHT',
  headingText: 'INT. GARAGE - NIGHT',
  forcedMarker: false,
);

/// Run the tests of what marks a conflicting passage in the screenplay's own surfaces.
void main() {
  testWidgets('the scene list marks the scenes holding a conflict with a dot', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptEditorScenePanel(
          scenes: const [_heading, _heading],
          currentLine: 0,
          onSceneSelected: (_) {},
          conflictedSceneIndexes: const {1},
        ),
      ),
    );

    final tr = Tr.of(tester.element(find.byType(OcptEditorScenePanel)));
    expect(find.byTooltip(tr.conflictSceneDotTooltip), findsOneWidget);
  });

  testWidgets('the scene list shows no dot without a conflict', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptEditorScenePanel(scenes: const [_heading], currentLine: 0, onSceneSelected: (_) {}),
      ),
    );

    final tr = Tr.of(tester.element(find.byType(OcptEditorScenePanel)));
    expect(find.byTooltip(tr.conflictSceneDotTooltip), findsNothing);
  });

  testWidgets('the inspector opens its conflicts group with a count and a way to the tab', (
    tester,
  ) async {
    var requested = 0;
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptEditorInspectorPanel(
          scene: _heading,
          sceneOrdinal: 4,
          statistics: const FountainSceneStatistics(
            speakingCharacters: [],
            wordCount: 0,
            pageEighths: 3,
          ),
          conflictCount: 2,
          onConflictsRequested: () => requested++,
        ),
      ),
    );

    final tr = Tr.of(tester.element(find.byType(OcptEditorInspectorPanel)));
    expect(find.text(tr.conflictInspectorGroupTitle(2)), findsOneWidget);

    await tester.tap(find.text(tr.conflictsSyncPanelView));
    expect(requested, 1);
  });

  testWidgets('the inspector has no conflicts group when the scene has none', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(
        const OcptEditorInspectorPanel(
          scene: _heading,
          sceneOrdinal: 4,
          statistics: FountainSceneStatistics(speakingCharacters: [], wordCount: 0, pageEighths: 3),
        ),
      ),
    );

    final tr = Tr.of(tester.element(find.byType(OcptEditorInspectorPanel)));
    expect(find.text(tr.conflictInspectorGroupTitle(0)), findsNothing);
    expect(find.text(tr.conflictsSyncPanelView), findsNothing);
  });

  testWidgets('the popover of a passage shows the same card, without its place', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [testConflictGroup()]));
    await tester.pumpWidget(
      wrapWithConflicts(
        Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptConflictPopover.show(
                context,
                groupId: 'conflict-1',
                globalPosition: const Offset(100, 100),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        bloc: bloc,
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.text('open')));
    expect(find.text(tr.conflictPopoverTitle), findsOneWidget);
    expect(find.text(tr.conflictActionKeep), findsOneWidget);
    expect(find.text(tr.conflictsLocationScreenplayPassage(4)), findsNothing);
    expect(find.textContaining(tr.conflictKeptInTextLabel), findsOneWidget);
  });

  testWidgets('the popover closes by itself once the conflict is no longer open', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [testConflictGroup()]));
    await tester.pumpWidget(
      wrapWithConflicts(
        Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptConflictPopover.show(
                context,
                groupId: 'conflict-1',
                globalPosition: const Offset(200, 100),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        bloc: bloc,
        width: 800,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.text('open')));
    expect(find.text(tr.conflictPopoverTitle), findsOneWidget);

    bloc.seed(
      testConflictsState(
        groups: [
          testConflictGroup(decisions: [testDecision()]),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(tr.conflictPopoverTitle), findsNothing);
  });

  testWidgets('the raw source tints the conflicting passage', (tester) async {
    final controller = OcptEditorSearchTextController(text: 'one\ntwo\nthree')
      ..updateConflictRanges(const [(4, 7)]);
    addTearDown(controller.dispose);
    late TextSpan span;
    await tester.pumpWidget(
      wrapWithConflicts(
        Builder(
          builder: (context) {
            span = controller.buildTextSpan(context: context, withComposing: false);

            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final tinted = span.children!.whereType<TextSpan>().where(
      (part) => part.style?.backgroundColor != null,
    );
    expect(tinted.single.text, 'two');
  });
}
