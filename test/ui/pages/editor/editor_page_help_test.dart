// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_line_attributions.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_note_marker.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_note_popover.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_block_type_dropdown.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_find_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_source_field.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_note_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor/super_editor_test.dart';

import '../../../ocpt_result_expectations.dart';
import 'editor_page_scenarios_test_doubles.dart';
import 'super_editor/ocpt_styled_screenplay_editor_test_doubles.dart';

/// The size of a phone.
const _phone = Size(390, 844);

/// The size of a window below the compact breakpoint that is no phone.
const _compact = Size(700, 900);

/// The size of a wide window.
const _wide = Size(1400, 900);

/// Run a right-click [testWidgets] case with a desktop [defaultTargetPlatform], which is what
/// makes the styled editor build the mouse interactor that receives a secondary tap.
void _testWidgetsAsDesktop(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await body(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

/// Run the tests of the help of the screenplay mode: when it opens, and that what its pages say is
/// what the mounted mode does.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;

  final harness = EditorScenarioHarness();

  setUpAll(harness.setUpAll);
  tearDownAll(harness.tearDownAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Mount the page in styled editing at [size].
  Future<void> mountStyled(WidgetTester tester, Size size) async {
    await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
    await harness.mount(tester, size: size);
  }

  /// The document the styled editor shows.
  MutableDocument document() => SuperEditorInspector.findDocument()! as MutableDocument;

  /// The node whose text is [text].
  ParagraphNode nodeWith(String text) =>
      [for (var i = 0; i < document().nodeCount; i++) document().getNodeAt(i)! as ParagraphNode]
          .firstWhere((node) => node.text.toPlainText() == text);

  /// The type of the node [node] is written as.
  FountainLineType? typeOf(ParagraphNode node) =>
      OcptFountainLineAttributions.typeOfAttributionValue(
        document().getNodeById(node.id)!.getMetadataValue("blockType"),
      );

  /// Read the modes this device saw the help of, once the real event loop wrote them.
  Future<Set<OcptWorkspaceMode>> seen(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

    return await harness.propertiesManager.modeHelpSeenModes.loadOrNull() ?? const {};
  }

  /// Let the real event loop go on for a while, to prove that nothing opens.
  Future<void> waitForNothing(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  group('the help opens by itself', () {
    testWidgets('once, the first time, and not again at the next opening', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(dialog, findsOneWidget);
      expect(find.text(harness.trOf(tester).editorHelpTypingTitle), findsOneWidget);

      await harness.tap(tester, find.text(harness.trOf(tester).modeHelpSkipAction));
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.screenplay});

      await harness.mount(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });

    testWidgets('on an empty screenplay too', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.editorMode.store(OcptEditorMode.styled);
      await harness.seedScreenplay('');
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(dialog, findsOneWidget);
    });

    testWidgets('not under a read-only preview, which leaves the mode unseen', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester);
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    for (final size in [_wide, _compact]) {
      testWidgets('not while the raw Fountain text is shown, at ${size.width.toInt()}', (
        tester,
      ) async {
        await harness.propertiesManager.modeHelpAutomatic.store(true);
        await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
        await harness.mount(tester, size: size);
        await waitForNothing(tester);

        expect(find.byType(OcptEditorSourceField), findsOneWidget);
        expect(dialog, findsNothing);
        expect(await seen(tester), isEmpty);
      });
    }

    testWidgets('not when the raw text is left once the mode has opened, which waits for the '
        'next opening', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
      await harness.mount(tester);
      await waitForNothing(tester);
      expect(find.byType(OcptEditorSourceField), findsOneWidget);

      await harness.tap(
        tester,
        find.byTooltip(harness.trOf(tester).editorSwitchToStyledModeTooltip),
      );
      await waitForNothing(tester);

      expect(find.byType(OcptEditorSourceField), findsNothing);
      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);

      await harness.unmount(tester);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
      expect(dialog, findsOneWidget);
    });

    testWidgets('on a phone, which shows styled editing whatever mode is remembered', (
      tester,
    ) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.editorMode.store(OcptEditorMode.raw);
      await harness.mount(tester, size: _phone);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(find.byType(OcptEditorSourceField), findsNothing);
      expect(dialog, findsOneWidget);
    });

    testWidgets('the predicate says no to a preview and to raw editing', (tester) async {
      expect(ocptEditorCanOpenHelp(isReadOnly: true, isRawMode: false), isFalse);
      expect(ocptEditorCanOpenHelp(isReadOnly: false, isRawMode: true), isFalse);
      expect(ocptEditorCanOpenHelp(isReadOnly: false, isRawMode: false), isTrue);
    });

    testWidgets('and the entry of the menu, the first one, opens it again', (tester) async {
      await harness.mount(tester);
      expect(dialog, findsNothing);

      await tester.tap(find.byType(PopupMenuButton<void>));
      await tester.pumpAndSettle();
      final tr = harness.trOf(tester);
      final entries = tester.widgetList<PopupMenuItem<void>>(find.byType(PopupMenuItem<void>));
      expect((entries.first.child! as Text).data, tr.modeHelpMenuEntry);

      await tester.tap(find.text(tr.modeHelpMenuEntry));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
    });
  });

  group('page 1: Enter and Tab', () {
    for (final (size, isSaid) in [(_wide, true), (_compact, true), (_phone, false)]) {
      testWidgets('says the three pages are about styled editing only where raw editing exists, '
          'at ${size.width.toInt()}', (tester) async {
        await mountStyled(tester, size);
        final tr = harness.trOf(tester);
        final pages = ocptEditorHelpPagesOf(tester.element(find.byType(Scaffold).first));

        expect(pages.first.body.contains(tr.editorHelpStyledEditingSentence), isSaid);
        expect(pages.first.body.contains('Without a keyboard'), isFalse);
      });
    }

    testWidgets('Enter at the end of a character name starts the dialogue', (tester) async {
      await mountStyled(tester, _wide);
      final sarah = nodeWith('SARAH');
      await tester.placeCaretInParagraph(sarah.id, 5);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 20));

      final after = document().getNodeAfterById(sarah.id)! as ParagraphNode;
      expect(typeOf(after), FountainLineType.dialogue);
    });

    testWidgets('Enter at the end of a dialogue starts an action', (tester) async {
      await mountStyled(tester, _wide);
      final dialogue = nodeWith('Smells like Sunday.');
      await tester.placeCaretInParagraph(dialogue.id, dialogue.text.length);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 20));

      final after = document().getNodeAfterById(dialogue.id)! as ParagraphNode;
      expect(typeOf(after), FountainLineType.action);
    });

    testWidgets('Tab changes the type one step, Shift+Tab goes back', (tester) async {
      await mountStyled(tester, _wide);
      final action = nodeWith('Something moves in the dark.');
      await tester.placeCaretInParagraph(action.id, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 20));
      expect(typeOf(nodeWith('Something moves in the dark.')), FountainLineType.character);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump(const Duration(milliseconds: 20));
      expect(typeOf(nodeWith('Something moves in the dark.')), FountainLineType.action);
    });
  });

  group('page 2: the type of a block', () {
    testWidgets('a wide window has the dropdown of the toolbar, which changes the type', (
      tester,
    ) async {
      await mountStyled(tester, _wide);
      final tr = harness.trOf(tester);
      final action = nodeWith('Something moves in the dark.');
      await tester.placeCaretInParagraph(action.id, 0);
      await tester.pump();

      expect(find.byTooltip(tr.editorBlockTypeDropdownTooltip), findsOneWidget);
      await tester.tap(find.byType(OcptEditorBlockTypeDropdown));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.editorBlockTypeDialogue).last);
      await tester.pump(const Duration(milliseconds: 20));

      expect(typeOf(nodeWith('Something moves in the dark.')), FountainLineType.dialogue);
    });

    for (final size in [_compact, _phone]) {
      testWidgets('${size.width.toInt()} wide has the Format button, whose Block type changes it', (
        tester,
      ) async {
        await mountStyled(tester, size);
        final tr = harness.trOf(tester);
        final action = nodeWith('Something moves in the dark.');
        await tester.placeCaretInParagraph(action.id, 0);
        await tester.pump();

        expect(find.byType(OcptEditorBlockTypeDropdown), findsNothing);
        await tester.tap(find.byTooltip(tr.editorFormatMenuTooltip));
        await tester.pumpAndSettle();
        await tester.tap(find.text(tr.editorContextMenuBlockTypeSubmenu));
        await tester.pumpAndSettle();
        await tester.tap(find.text(tr.editorBlockTypeDialogue));
        await tester.pump(const Duration(milliseconds: 20));

        expect(typeOf(nodeWith('Something moves in the dark.')), FountainLineType.dialogue);
      });
    }

    _testWidgetsAsDesktop('a right click offers the same choice', (tester) async {
      await mountStyled(tester, _wide);
      final tr = harness.trOf(tester);
      final action = nodeWith('Something moves in the dark.');
      await tester.tapAt(
        SuperEditorInspector.findComponentOffset(action.id, Alignment.centerLeft) +
            const Offset(4, 0),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();

      expect(find.text(tr.editorContextMenuBlockTypeSubmenu), findsOneWidget);
    });
  });

  group('page 3: the notes', () {
    for (final size in [_wide, _compact]) {
      _testWidgetsAsDesktop(
        '${size.width.toInt()} wide: a right click inserts a note, its bubble opens it',
        (tester) async {
          await mountStyled(tester, size);
          final tr = harness.trOf(tester);
          final action = nodeWith('Something moves in the dark.');
          await tester.tapAt(
            SuperEditorInspector.findComponentOffset(action.id, Alignment.centerLeft) +
                const Offset(4, 0),
            buttons: kSecondaryButton,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(tr.editorContextMenuInsertNoteAction));
          await pumpPastSettleDebounce(tester);

          expect(find.byType(OcptFountainNoteMarker), findsOneWidget);
          final isOpen = size == _wide
              ? find.byType(OcptNoteCard)
              : find.byType(OcptStyledNotePopover);
          expect(isOpen, findsOneWidget);

          // Write the note (an empty one is dropped as soon as the caret leaves it), click
          // elsewhere, then the bubble: the note opens again.
          await tester.enterText(
            find.descendant(of: isOpen, matching: find.byType(TextField)),
            'Whisper this.',
          );
          await pumpPastSettleDebounce(tester);
          await tester.placeCaretInParagraph(nodeWith('SARAH').id, 0);
          await pumpPastSettleDebounce(tester);
          await tester.tap(find.byType(OcptFountainNoteMarker));
          await pumpPastSettleDebounce(tester);
          expect(isOpen, findsOneWidget);
        },
      );
    }

    testWidgets('a phone has no page for the notes', (tester) async {
      await mountStyled(tester, _phone);
      final pages = ocptEditorHelpPagesOf(tester.element(find.byType(Scaffold).first));
      final tr = harness.trOf(tester);

      expect(pages.map((page) => page.title), isNot(contains(tr.editorHelpNotesTitle)));
      expect(pages, hasLength(3));
    });
  });

  group('page 4: finding and laying out', () {
    testWidgets('the entries of the menu find, replace, simulate pages, set up the page and the '
        'title page', (tester) async {
      await mountStyled(tester, _wide);
      final tr = harness.trOf(tester);

      await harness.tapOverflowEntry(tester, tr.editorFindAction);
      expect(
        find.descendant(of: find.byType(OcptEditorFindBar), matching: find.byType(TextField)),
        findsOneWidget,
      );

      await harness.tapOverflowEntry(tester, tr.editorFindAndReplaceAction);
      expect(
        find.descendant(of: find.byType(OcptEditorFindBar), matching: find.byType(TextField)),
        findsNWidgets(2),
      );

      final isSimulated = await harness.propertiesManager.isPageSimulationEnabled.loadOrNull();
      await harness.tapOverflowEntry(tester, tr.editorTogglePageSimulationAction);
      expect(
        await harness.propertiesManager.isPageSimulationEnabled.loadOrNull(),
        isNot(isSimulated ?? false),
      );

      await harness.tapOverflowEntry(tester, tr.editorPageSetupAction);
      expect(find.byType(Dialog), findsOneWidget);
      await harness.tap(tester, find.text(tr.editorPageSetupCancelAction));

      await harness.tapOverflowEntry(tester, tr.editorTitlePageAction);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.widgetWithText(TextField, tr.editorTitlePageTitleLabel), findsOneWidget);
    });

    testWidgets('a phone menu has the entries its words name', (tester) async {
      await mountStyled(tester, _phone);
      final tr = harness.trOf(tester);
      await tester.tap(find.byType(PopupMenuButton<void>).last);
      await tester.pumpAndSettle();

      for (final label in [
        tr.editorFindAction,
        tr.editorFindAndReplaceAction,
        tr.editorPageSetupAction,
        tr.editorTitlePageAction,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });
  });

  group('page 2 and 3 words on a window resized with the help open', () {
    testWidgets('follow it, and the notes page appears with the width', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptModeHelpDialog.show(
                context,
                pagesBuilder: ocptEditorHelpPagesOf,
                isAutomatic: true,
                onAutomaticChanged: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));
      await tester.tap(find.text(tr.modeHelpNextAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.modeHelpNextAction));
      await tester.pumpAndSettle();
      expect(find.text(tr.modeHelpDoneAction), findsOneWidget);
      expect(find.text(tr.editorHelpFindTitle), findsOneWidget);

      tester.view.physicalSize = _wide;
      await tester.pumpAndSettle();

      // The page the reader is on is still the one shown, the notes page now coming before it.
      expect(find.text(tr.editorHelpFindTitle), findsOneWidget);
      expect(find.text(tr.modeHelpDoneAction), findsOneWidget);
      expect(find.text(tr.modeHelpNextAction), findsNothing);

      await tester.tap(find.text(tr.modeHelpPreviousAction));
      await tester.pumpAndSettle();
      expect(find.text(tr.editorHelpNotesTitle), findsOneWidget);
    });
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a window of 700 px': Size(700, 900),
      'a tablet': Size(900, 700),
      'a PC': Size(1400, 900),
    };

    for (final entry in sizes.entries) {
      for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
        testWidgets('${entry.key}, at the largest text size, holds the pages in $locale', (
          tester,
        ) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: ocpt_theme.ocptTheme.darkThemeData,
              locale: locale,
              localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
              supportedLocales: Tr.delegate.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => OcptModeHelpDialog.show(
                    context,
                    pagesBuilder: ocptEditorHelpPagesOf,
                    isAutomatic: true,
                    onAutomaticChanged: (_) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));
          final count = entry.value.width <= 600 ? 3 : 4;

          for (var page = 0; page < count; page++) {
            expect(tester.takeException(), isNull);
            final button = find.text(
              page < count - 1 ? tr.modeHelpNextAction : tr.modeHelpDoneAction,
            );
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            if (page < count - 1) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
