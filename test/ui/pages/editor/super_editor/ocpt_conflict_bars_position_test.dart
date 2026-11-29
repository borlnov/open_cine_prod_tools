// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_spans.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_conflict_bars_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_screenplay_editor.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_conflict_bar_left.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:super_editor/super_editor.dart';

import 'ocpt_styled_screenplay_editor_test_doubles.dart';

/// The text the bars are drawn over: one scene, whose action is the conflicting passage.
const _text = 'INT. HOUSE - DAY #1#\n\nMarc enters without a word.\n\nHe sits.\n';

/// Run the tests of where the margin bar of a conflicting passage stands in the styled editor.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;

  const pageSetup = OcptPageSetup.standard();
  const tooltip = 'Conflict';

  /// Mount the styled editor with a bar over the action, and answer the rectangles that matter.
  Future<({Rect bar, Rect page, Rect action, Rect number, double expectedLeft})> pump(
    WidgetTester tester, {
    required bool isPageSimulationEnabled,
    required bool areSceneNumbersVisible,
    required bool isCompact,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final expectedLeft = ocptConflictBarLeft(
      pageSetup: pageSetup,
      zoom: 1,
      areSceneNumbersVisible: areSceneNumbersVisible,
      isCompactFluid: isCompact && !isPageSimulationEnabled,
    );
    final start = _text.indexOf('Marc');
    await tester.pumpWidget(
      testWrap(
        OcptStyledScreenplayEditor(
          text: _text,
          pageSetup: pageSetup,
          isPageSimulationEnabled: isPageSimulationEnabled,
          areSceneNumbersVisible: areSceneNumbersVisible,
          isCompact: isCompact,
          isSpellCheckVisible: false,
          onTextChanged: (_) {},
          onCaretLineChanged: (_) {},
          jumpRequest: null,
          conflictBars: OcptConflictBars(
            spans: [
              OcptConflictSpan(
                groupId: 'conflict-1',
                startLine: 2,
                lineCount: 1,
                startOffset: start,
                endOffset: start + 'Marc enters without a word.'.length,
              ),
            ],
            left: expectedLeft,
            tooltip: tooltip,
            onTapped: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return (
      bar: tester.getRect(find.byTooltip(tooltip)),
      // The editor is the page itself in the page simulation, and the whole surface when fluid.
      page: tester.getRect(find.byType(SuperEditor)),
      action: tester.getRect(find.textContaining('Marc enters', findRichText: true)),
      number: areSceneNumbersVisible ? tester.getRect(find.text('1').first) : Rect.zero,
      expectedLeft: expectedLeft,
    );
  }

  for (final isPageSimulationEnabled in [true, false]) {
    for (final areSceneNumbersVisible in [true, false]) {
      final surface = isPageSimulationEnabled ? 'the page simulation' : 'the fluid surface';
      final numbers = areSceneNumbersVisible ? 'with' : 'without';
      testWidgets('on $surface $numbers scene numbers the bar stands in the page margin, left of '
          'the numbers and of the action text', (tester) async {
        final rects = await pump(
          tester,
          isPageSimulationEnabled: isPageSimulationEnabled,
          areSceneNumbersVisible: areSceneNumbersVisible,
          isCompact: !isPageSimulationEnabled,
        );

        final pageLeft = rects.page.left;
        // The strip a click lands on starts two pixels before the bar itself.
        expect(rects.bar.left, closeTo(pageLeft + rects.expectedLeft - 2, 1));
        expect(rects.bar.left + 2, greaterThanOrEqualTo(pageLeft));
        expect(rects.bar.left + 2 + 3, lessThan(rects.action.left));
        if (areSceneNumbersVisible) {
          // The number is right-aligned in the gutter: its single digit ends the box.
          final layout = OcptEditorPreviewLayout(metrics: pageSetup.toMetrics());
          final digitLeft = rects.number.right - layout.glyphWidth;
          expect(rects.bar.left + 2 + 3, lessThanOrEqualTo(digitLeft));
        }
      });
    }
  }

  testWidgets('the bar leaves room for the scene numbers: it stands further left with them', (
    tester,
  ) async {
    final withNumbers = ocptConflictBarLeft(
      pageSetup: pageSetup,
      zoom: 1,
      areSceneNumbersVisible: true,
      isCompactFluid: false,
    );
    final without = ocptConflictBarLeft(
      pageSetup: pageSetup,
      zoom: 1,
      areSceneNumbersVisible: false,
      isCompactFluid: false,
    );
    final zoomed = ocptConflictBarLeft(
      pageSetup: pageSetup,
      zoom: 2,
      areSceneNumbersVisible: true,
      isCompactFluid: false,
    );

    expect(withNumbers, lessThan(without));
    expect(zoomed, greaterThan(withNumbers));
    expect(withNumbers, greaterThanOrEqualTo(0));
  });
}
