// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key, Size;
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_screenplay_editor.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_mode_toggle.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_scene_panel.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor/super_editor_test.dart';

import 'editor_page_scenarios_test_doubles.dart';

/// Run the tests of the editor page on a phone.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;

  final harness = EditorScenarioHarness();

  setUpAll(harness.setUpAll);
  tearDownAll(harness.tearDownAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("a scene picked in the list shows the page", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.mount(tester, size: const Size(390, 844));
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      expect(find.byType(OcptEditorScenePanel), findsOneWidget);

      await harness.tap(
        tester,
        find.descendant(
          of: find.byType(OcptEditorScenePanel),
          matching: find.textContaining("EXT. GARDEN"),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(OcptEditorScenePanel), findsNothing);
      expect(find.byType(OcptStyledScreenplayEditor), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("moving the caret from scene to scene raises no sheet", (tester) async {
    await harness.mount(tester, size: const Size(390, 844));
    final document = tester.widget<SuperEditor>(find.byType(SuperEditor)).editor.context.document;
    final texts = [
      for (final node in document)
        if (node is TextNode && node.text.toPlainText().isNotEmpty) node,
    ];

    for (final node in [texts.first, texts.last]) {
      await tester.placeCaretInParagraph(node.id, 1);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key("workspace-sheet")), findsNothing);
    }
  });

  testWidgets("a phone offers no raw toggle, and its shortcut leaves the stored mode", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mount(tester, size: const Size(390, 844));

      expect(find.byType(OcptEditorModeToggle), findsNothing);

      // The shortcut only reaches the page once the focus is in it.
      await harness.tap(tester, find.byType(OcptStyledScreenplayEditor));
      await harness.chord(tester, LogicalKeyboardKey.keyM, shift: true);

      expect((await harness.propertiesManager.editorMode.load()).value, OcptEditorMode.styled);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("the shortcut still switches at a tablet width", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mount(tester, size: const Size(700, 900));

      await harness.tap(tester, find.byType(OcptStyledScreenplayEditor));
      await harness.chord(tester, LogicalKeyboardKey.keyM, shift: true);

      expect((await harness.propertiesManager.editorMode.load()).value, OcptEditorMode.raw);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("a tablet width still offers the raw toggle, which switches", (tester) async {
    await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
    await harness.mount(tester, size: const Size(700, 900));
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));

    expect((await harness.propertiesManager.editorMode.load()).value, OcptEditorMode.raw);
  });
}
