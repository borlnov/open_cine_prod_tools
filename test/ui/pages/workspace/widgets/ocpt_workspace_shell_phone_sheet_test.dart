// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

import 'ocpt_workspace_shell_test_doubles.dart';

/// A mode as the shell sees it on a phone: a centre with a field and a row to press, and a tabbed
/// right dock with a field, a button and a long list.
class _ModeHarness extends StatefulWidget {
  /// Whether the list of the left dock is the home screen of the mode.
  final bool isListFirst;

  /// Class constructor
  const _ModeHarness({required this.isListFirst});

  /// Create the state holding the flags.
  @override
  State<_ModeHarness> createState() => _ModeHarnessState();
}

/// The state of [_ModeHarness].
class _ModeHarnessState extends State<_ModeHarness> {
  /// The controller of the dock fractions.
  final OcptWorkspaceDockLayoutController _controller = OcptWorkspaceDockLayoutController(
    leftFraction: OcptWorkspaceDock.leftDefaultFraction,
    rightFraction: OcptWorkspaceDock.rightDefaultFraction,
  );

  /// Whether the right dock is open.
  bool _isRightOpen = false;

  /// Whether the left dock is open.
  bool _isLeftOpen = true;

  /// The number of the row shown in the right dock.
  int _row = 0;

  /// Build the shell.
  @override
  Widget build(BuildContext context) => OcptWorkspaceShell(
    title: "My Movie",
    isDirty: false,
    onBack: () {},
    isLeftPanelFirst: widget.isListFirst,
    isCentreEmpty: widget.isListFirst,
    isLeftDockOpen: _isLeftOpen,
    onToggleLeftDock: () => setState(() => _isLeftOpen = !_isLeftOpen),
    isRightDockOpen: _isRightOpen,
    onToggleRightDock: () => setState(() => _isRightOpen = !_isRightOpen),
    onHelpRequested: () => setState(() => _isRightOpen = true),
    statusBar: const SizedBox(height: 24, child: Text("status")),
    leftPanel: _isLeftOpen ? const Text("left panel") : null,
    rightPanel: !_isRightOpen
        ? null
        : OcptRightDockFrame(
            tabs: [OcptRightDockTabLabel(label: "Tab", isActive: true, onTap: () {})],
            closeTooltip: "close the dock",
            onClose: () => setState(() => _isRightOpen = false),
            body: ListView(
              children: [
                Text("row $_row"),
                const TextField(key: Key("sheet field")),
                TextButton(onPressed: () {}, child: const Text("sheet button")),
                for (var i = 0; i < 40; i++) SizedBox(height: 40, child: Text("line $i")),
              ],
            ),
          ),
    dockLayoutController: _controller,
    centre: Column(
      key: const Key("centre"),
      children: [
        const TextField(key: Key("centre field")),
        const TextField(key: Key("other centre field")),
        TextButton(
          onPressed: () => setState(() {
            _row += 1;
            _isRightOpen = true;
          }),
          child: const Text("press a row"),
        ),
        const Expanded(child: SizedBox.shrink()),
        const Text("last line"),
      ],
    ),
  );

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// Run the tests of the sheet the right dock is on a phone.
void main() {
  final surface = find.byKey(const Key("workspace-sheet"));
  final handle = find.byKey(const Key("workspace-sheet-handle"));
  final centre = find.byKey(const Key("centre"));
  final sheetField = find.byKey(const Key("sheet field"));
  final centreField = find.byKey(const Key("centre field"));

  /// Mount the harness on a window of [size], with the keyboard scope driven by [keyboard].
  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool isListFirst = false,
    ValueNotifier<bool>? keyboard,
    double textScale = 1,
    bool reducedMotion = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notifier = keyboard ?? ValueNotifier(false);
    await tester.pumpWidget(
      wrapInApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reducedMotion),
            child: ValueListenableBuilder(
              valueListenable: notifier,
              builder: (context, isOpen, child) =>
                  OcptWorkspaceKeyboardScope(isOpen: isOpen, child: child!),
              child: _ModeHarness(isListFirst: isListFirst),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Read the localizations of the mounted shell.
  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Get the height of the row the sheet and the centre share, read from the centre while no sheet
  /// is open.
  double rowHeight(WidgetTester tester) => tester.getSize(centre).height;

  /// Get the height of the sheet.
  double sheetHeight(WidgetTester tester) => tester.getSize(surface).height;

  /// Open the sheet the way a selection of the mode does.
  Future<void> pressRow(WidgetTester tester) => tap(tester, find.text("press a row"));

  /// Open the sheet from the toolbar.
  Future<void> toggleFromToolbar(WidgetTester tester) =>
      tap(tester, find.byTooltip(trOf(tester).workspaceToggleRightDockTooltip));

  /// Drag the handle down by [offset] (up when negative), slowly, and settle.
  Future<void> dragHandle(WidgetTester tester, double offset) async {
    await tester.timedDrag(handle, Offset(0, offset), const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  group("the sheet", () {
    testWidgets("holds the panel as it is, under a handle, with no scrim", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);

      await pressRow(tester);

      expect(handle, findsOneWidget);
      expect(find.text("Tab"), findsOneWidget);
      expect(find.byTooltip("close the dock"), findsOneWidget);
      expect(tester.getSize(surface).width, 390);
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
      // Nothing dims the centre or takes its taps: another row is pressed through.
      await pressRow(tester);
      expect(find.text("row 2"), findsOneWidget);
    });

    testWidgets("opens whole from the toolbar", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);

      await toggleFromToolbar(tester);

      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
    });

    testWidgets("opens whole from a help that opens in the dock", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);

      await tap(tester, find.byType(PopupMenuButton<void>));
      await tap(tester, find.text(trOf(tester).workspaceHelpTooltip));

      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
    });

    testWidgets("goes whole for the help when it is already half open", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tap(tester, find.byType(PopupMenuButton<void>));
      await tap(tester, find.text(trOf(tester).workspaceHelpTooltip));

      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
    });

    testWidgets("keeps its height when another row is pressed", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);
      await tap(tester, handle);
      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
      await tap(tester, handle);

      await pressRow(tester);

      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
    });

    testWidgets("announces what a tap on its handle does", (tester) async {
      final semantics = tester.ensureSemantics();
      await mount(tester);
      await pressRow(tester);

      expect(find.bySemanticsLabel(trOf(tester).workspaceSheetExpandLabel), findsOneWidget);
      await tap(tester, handle);
      expect(find.bySemanticsLabel(trOf(tester).workspaceSheetReduceLabel), findsOneWidget);
      semantics.dispose();
    });
  });

  group("a drag on the handle", () {
    testWidgets("is followed by the sheet, the centre staying as it was", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);
      final centreHeight = tester.getSize(centre).height;

      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -70));
      await tester.pump();

      expect(sheetHeight(tester), greaterThan(row / 2 + 60));
      expect(tester.getSize(centre).height, centreHeight);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets("takes the tab strip too", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tester.timedDrag(find.text("Tab"), Offset(0, -row / 2), const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
    });

    testWidgets("left slowly settles on the nearest height", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await dragHandle(tester, -row * 0.15);
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));

      await dragHandle(tester, -row * 0.35);
      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));

      await dragHandle(tester, row * 0.4);
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
    });

    testWidgets("flung goes to the next height in its direction", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tester.fling(handle, const Offset(0, -60), 1500);
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));

      await tester.fling(handle, const Offset(0, 60), 1500);
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));

      await tester.fling(handle, const Offset(0, 60), 1500);
      await tester.pumpAndSettle();
      expect(surface, findsNothing);
    });

    testWidgets("well under half closes the sheet, a little under does not", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await dragHandle(tester, 40);
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));

      await dragHandle(tester, 120);
      expect(surface, findsNothing);
      expect(tester.getSize(centre).height, row);
      // The mode reads its dock closed: the next row opens it again, half.
      await pressRow(tester);
      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
    });

    testWidgets("is not what scrolling the content does", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tester.drag(find.text("line 1"), const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.drag(find.text("line 4"), const Offset(0, 400));
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
    });
  });

  group("the focus", () {
    testWidgets("of a field of the sheet raises it whole", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tap(tester, sheetField);

      expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
    });

    testWidgets("is not taken by a button of the sheet", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);
      await pressRow(tester);

      await tap(tester, find.text("sheet button"));

      expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));
    });

    testWidgets("elsewhere with the keyboard up hides the sheet and keeps it", (tester) async {
      final keyboard = ValueNotifier(false);
      await mount(tester, keyboard: keyboard);
      final row = rowHeight(tester);
      await pressRow(tester);
      await tester.enterText(sheetField, "kept");
      await tester.pumpAndSettle();
      // Back to half, so that the field of the centre can be reached.
      await tap(tester, handle);
      await tap(tester, centreField);

      keyboard.value = true;
      await tester.pumpAndSettle();

      expect(surface, findsNothing);
      // The status bar leaves with the keyboard, and the centre takes its place too.
      expect(tester.getSize(centre).height, row + 24);
      expect(find.text("status"), findsNothing);
      expect(find.text("kept", skipOffstage: false), findsOneWidget);

      keyboard.value = false;
      await tester.pumpAndSettle();

      expect(surface, findsOneWidget);
      expect(find.text("kept"), findsOneWidget);
    });

    testWidgets("in the sheet leaves it on show while the keyboard is up", (tester) async {
      final keyboard = ValueNotifier(false);
      await mount(tester, keyboard: keyboard);
      await pressRow(tester);
      await tap(tester, sheetField);

      keyboard.value = true;
      await tester.pumpAndSettle();

      expect(surface, findsOneWidget);
    });

    testWidgets("lost by a field of the sheet does not hide it", (tester) async {
      final keyboard = ValueNotifier(false);
      await mount(tester, keyboard: keyboard);
      await pressRow(tester);
      await tap(tester, sheetField);
      keyboard.value = true;
      await tester.pumpAndSettle();

      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();

      expect(surface, findsOneWidget);
    });
  });

  group("a sheet opened while the keyboard is up for the centre", () {
    /// Mount the harness with the keyboard up for the field of the centre.
    Future<ValueNotifier<bool>> mountTyping(WidgetTester tester) async {
      final keyboard = ValueNotifier(false);
      await mount(tester, keyboard: keyboard);
      await tap(tester, centreField);
      keyboard.value = true;
      await tester.pumpAndSettle();

      return keyboard;
    }

    /// Tell whether the field of [finder] holds the focus.
    bool hasFocus(WidgetTester tester, Finder finder) => tester
        .widget<EditableText>(find.descendant(of: finder, matching: find.byType(EditableText)))
        .focusNode
        .hasPrimaryFocus;

    testWidgets("by the toolbar shows, the centre's focus dropped", (tester) async {
      await mountTyping(tester);

      await toggleFromToolbar(tester);

      expect(surface, findsOneWidget);
      expect(hasFocus(tester, centreField), isFalse);
    });

    testWidgets("by the help shows, the centre's focus dropped", (tester) async {
      await mountTyping(tester);

      await tap(tester, find.byType(PopupMenuButton<void>));
      await tap(tester, find.text(trOf(tester).workspaceHelpTooltip));

      expect(surface, findsOneWidget);
      expect(hasFocus(tester, centreField), isFalse);
    });

    testWidgets("by a selection shows half, the caret staying", (tester) async {
      await mountTyping(tester);

      await pressRow(tester);

      expect(surface, findsOneWidget);
      expect(hasFocus(tester, centreField), isTrue);
    });

    testWidgets("hides again for another field of the centre", (tester) async {
      await mountTyping(tester);
      await pressRow(tester);

      await tap(tester, find.byKey(const Key("other centre field")));

      expect(surface, findsNothing);
    });

    testWidgets("hides again when the keyboard comes back for the same field", (tester) async {
      final keyboard = await mountTyping(tester);
      await pressRow(tester);

      keyboard.value = false;
      await tester.pumpAndSettle();
      keyboard.value = true;
      await tester.pumpAndSettle();

      expect(surface, findsNothing);
    });
  });

  testWidgets("goes whole again for the same field tapped again", (tester) async {
    await mount(tester);
    final row = rowHeight(tester);
    await pressRow(tester);
    await tap(tester, sheetField);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tap(tester, handle);
    expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));

    await tap(tester, sheetField);

    expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
  });

  group("a wide window made compact with a field focused", () {
    for (final (name, field, width) in [
      ("the centre", centreField, 700.0),
      ("the dock", sheetField, 390.0),
    ]) {
      testWidgets("in $name throws nothing at $width", (tester) async {
        await mount(tester, size: const Size(1200, 844));
        await toggleFromToolbar(tester);
        await tap(tester, field);

        tester.view.physicalSize = Size(width, 844);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      });
    }
  });

  group("the centre", () {
    testWidgets("takes what a half sheet leaves", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);

      await pressRow(tester);

      expect(tester.getSize(centre).height, moreOrLessEquals(row / 2, epsilon: 1));
      expect(
        tester.getBottomLeft(find.text("last line")).dy,
        lessThanOrEqualTo(tester.getTopLeft(surface).dy),
      );
    });

    testWidgets("is not covered by a half sheet on a small phone", (tester) async {
      await mount(tester, size: const Size(360, 640));

      await pressRow(tester);

      expect(
        tester.getBottomLeft(centre).dy,
        lessThanOrEqualTo(tester.getTopLeft(surface).dy + 0.5),
      );
    });

    testWidgets("is not laid out again when the sheet goes whole", (tester) async {
      await mount(tester);
      await pressRow(tester);
      final half = tester.getSize(centre).height;

      await tap(tester, handle);

      expect(tester.getSize(centre).height, half);
    });

    testWidgets("keeps its whole height under a sheet opened whole", (tester) async {
      await mount(tester);
      final row = rowHeight(tester);

      await toggleFromToolbar(tester);

      expect(tester.getSize(centre).height, row);
    });
  });

  group("closing the sheet", () {
    for (final (exit, close) in <(String, Future<void> Function(WidgetTester))>[
      (
        "the system back",
        (tester) async {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        },
      ),
      ("its cross", (tester) => tap(tester, find.byTooltip("close the dock"))),
      ("the toolbar toggle", toggleFromToolbar),
      (
        "a drag",
        (tester) async {
          await tester.fling(
            find.byKey(const Key("workspace-sheet-handle")),
            const Offset(0, 600),
            2000,
          );
          await tester.pumpAndSettle();
        },
      ),
    ]) {
      testWidgets("by $exit gives a list-first mode its list back", (tester) async {
        await mount(tester, isListFirst: true);
        await toggleFromToolbar(tester);
        expect(surface, findsOneWidget);

        await close(tester);

        expect(surface, findsNothing);
        expect(find.text("left panel"), findsOneWidget);
      });
    }
  });

  group("the panel", () {
    testWidgets("keeps its state through its heights, the keyboard and a rotation", (tester) async {
      final keyboard = ValueNotifier(false);
      await mount(tester, keyboard: keyboard);
      await pressRow(tester);
      await tester.enterText(sheetField, "kept");
      await tester.pumpAndSettle();
      final state = tester.state(sheetField);

      await tap(tester, handle);
      keyboard.value = true;
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(600, 390);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.state(sheetField), same(state));
      expect(find.text("kept"), findsOneWidget);
    });

    testWidgets("is a drawer again above a phone, then a column", (tester) async {
      await mount(tester);
      await pressRow(tester);

      tester.view.physicalSize = const Size(700, 844);
      await tester.pumpAndSettle();
      expect(handle, findsNothing);
      expect(find.text("Tab"), findsOneWidget);

      tester.view.physicalSize = const Size(1200, 844);
      await tester.pumpAndSettle();
      expect(handle, findsNothing);
      expect(find.text("Tab"), findsOneWidget);
    });
  });

  testWidgets("plays no animation when the system asks for reduced motion", (tester) async {
    await mount(tester, reducedMotion: true);
    final row = rowHeight(tester);
    await tester.tap(find.text("press a row"));
    await tester.pump();
    await tester.pump();
    expect(sheetHeight(tester), moreOrLessEquals(row / 2, epsilon: 1));

    await tester.tap(handle);
    await tester.pump();

    expect(sheetHeight(tester), moreOrLessEquals(row, epsilon: 1));
  });

  testWidgets("overflows nothing on a small phone with large text", (tester) async {
    await mount(tester, size: const Size(320, 568), textScale: 2);
    await pressRow(tester);
    expect(tester.takeException(), isNull);

    await tap(tester, handle);

    expect(tester.takeException(), isNull);
  });
}
