// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_screenplay_editor.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_right_dock.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor/super_editor_test.dart';

import 'editor_page_scenarios_test_doubles.dart';

/// Run the tests of the editor page breakpoint.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;

  final harness = EditorScenarioHarness();

  setUpAll(harness.setUpAll);
  tearDownAll(harness.tearDownAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Moves the window to [width] and lets the shell rearrange itself.
  Future<void> resizeTo(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// The styled editor's document.
  MutableDocument styledDocument() => SuperEditorInspector.findDocument()! as MutableDocument;

  /// Makes a real styled edit on the last block and leaves it pending.
  Future<void> editLastBlock(WidgetTester tester) async {
    final last = styledDocument().getNodeAt(styledDocument().nodeCount - 1)! as ParagraphNode;
    await tester.placeCaretInParagraph(last.id, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets("a pending styled edit survives the window crossing the compact breakpoint", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mountWorkspace(tester);
      await editLastBlock(tester);

      await resizeTo(tester, 700);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(OcptStyledScreenplayEditor), findsOneWidget);
      expect(find.byType(SuperEditor), findsOneWidget);
      expect(styledDocument().getNodeAt(styledDocument().nodeCount - 1), isA<ParagraphNode>());

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(await harness.storedText(), contains("@SOMETHING MOVES IN THE DARK."));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("a raw preview hidden by a narrow window stays shut in styled mode once wide, and "
      "comes back in raw mode", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
      await harness.mountWorkspace(tester, size: const Size(700, 900));
      final tr = harness.trOf(tester);
      expect(find.byType(OcptEditorRightDock), findsNothing);

      await harness.tap(tester, find.byTooltip(tr.editorSwitchToStyledModeTooltip));
      await resizeTo(tester, 1400);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsNothing);

      await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));
      expect(find.byType(OcptEditorRightDock), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("at a compact width, going back to raw opens no preview drawer, and widening "
      "brings the preview column back", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
      await harness.mountWorkspace(tester, size: const Size(700, 900));
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.byTooltip(tr.editorSwitchToStyledModeTooltip));
      await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));
      expect(find.byType(OcptEditorRightDock), findsNothing);

      await resizeTo(tester, 1400);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("an editor loaded styled at a compact width opens no preview drawer going to raw, "
      "and widening brings the preview column back", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mountWorkspace(tester, size: const Size(700, 900));
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));
      expect(find.byType(OcptEditorRightDock), findsNothing);

      await resizeTo(tester, 1400);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("a preview column restored by widening is no drawer once narrow again", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mountWorkspace(tester, size: const Size(700, 900));
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));

      await resizeTo(tester, 1400);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsOneWidget);

      await resizeTo(tester, 700);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("a preview column reopened by going to raw while wide is no drawer once narrow", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mountWorkspace(tester, size: const Size(1400, 900));
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.editorSwitchToRawModeTooltip));
      expect(find.byType(OcptEditorRightDock), findsOneWidget);

      await resizeTo(tester, 700);
      await tester.pumpAndSettle();
      expect(find.byType(OcptEditorRightDock), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets("at a compact width the preview button still opens the preview drawer", (
    tester,
  ) async {
    await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
    await harness.mountWorkspace(tester, size: const Size(700, 900));
    final tr = harness.trOf(tester);
    expect(find.byType(OcptEditorRightDock), findsNothing);

    await harness.tap(tester, find.byTooltip(tr.editorTogglePreviewTooltip));
    expect(find.byType(OcptEditorRightDock), findsOneWidget);
  });

  testWidgets("leaving the page right after a styled edit flushes it to the project", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mount(tester);
      await editLastBlock(tester);

      await harness.unmount(tester);

      expect(tester.takeException(), isNull);
      expect(await harness.storedText(), contains("@SOMETHING MOVES IN THE DARK."));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  /// Opens the find bar with its replace row, types the query and the replacement, taps
  /// `Replace all`, crosses the breakpoint with the confirmation open and confirms.
  Future<void> replaceAllAcrossBreakpoint(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tapOverflowEntry(tester, tr.editorFindAndReplaceAction);
    await tester.enterText(harness.barFields.first, "Something");
    await tester.pumpAndSettle();
    await tester.enterText(harness.barFields.last, "Anything");
    await tester.pumpAndSettle();

    await harness.tap(tester, find.text(tr.editorReplaceAllAction));
    expect(find.byType(OcptConfirmDialog), findsOneWidget);

    await resizeTo(tester, 700);
    await tester.pumpAndSettle();
    await harness.tap(tester, find.text(tr.editorReplaceAllConfirmAction).last);
  }

  testWidgets("raw mode: Replace all confirmed after crossing the breakpoint still replaces", (
    tester,
  ) async {
    await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
    await harness.mountWorkspace(tester);
    // Raw mode is not available on a phone, but 700 px is a tablet.
    await replaceAllAcrossBreakpoint(tester);

    expect(tester.takeException(), isNull);
    expect(harness.rawText(tester), contains("Anything moves in the dark."));
  });

  testWidgets("styled mode: Replace all confirmed after crossing the breakpoint still replaces", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mountWorkspace(tester);
      await replaceAllAcrossBreakpoint(tester);

      expect(tester.takeException(), isNull);
      final texts = [
        for (var index = 0; index < styledDocument().nodeCount; index++)
          (styledDocument().getNodeAt(index)! as ParagraphNode).text.toPlainText(),
      ];
      expect(texts, contains("Anything moves in the dark."));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
