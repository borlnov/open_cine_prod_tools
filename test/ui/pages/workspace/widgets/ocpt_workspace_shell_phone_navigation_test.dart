// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_drawer_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';

import 'ocpt_workspace_shell_test_doubles.dart';

/// A mode as the shell sees it: a list on the left, an inspector on the right, and a centre that
/// shows what is chosen, or nothing.
class _ModeHarness extends StatefulWidget {
  /// Whether the list is the home screen of the mode.
  final bool isListFirst;

  /// Whether something is chosen from the start.
  final bool startsChosen;

  /// Whether both docks start open.
  final bool startsOpen;

  /// Class constructor
  const _ModeHarness({
    required this.isListFirst,
    required this.startsChosen,
    required this.startsOpen,
  });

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

  /// Whether the left dock is open.
  late bool _isLeftOpen = widget.startsOpen;

  /// Whether the right dock is open.
  late bool _isRightOpen = widget.startsOpen;

  /// Whether something is chosen, which the centre then shows.
  late bool _isChosen = widget.startsChosen;

  /// Build the shell.
  @override
  Widget build(BuildContext context) => OcptWorkspaceShell(
    title: "My Movie",
    isDirty: false,
    onBack: () => Navigator.of(context).pop(),
    isLeftPanelFirst: widget.isListFirst,
    isCentreEmpty: !_isChosen,
    isLeftDockOpen: _isLeftOpen,
    onToggleLeftDock: () => setState(() => _isLeftOpen = !_isLeftOpen),
    isRightDockOpen: _isRightOpen,
    onToggleRightDock: () => setState(() => _isRightOpen = !_isRightOpen),
    leftPanel: !_isLeftOpen
        ? null
        : Builder(
            builder: (context) => Column(
              children: [
                const Text("left panel"),
                TextButton(
                  onPressed: () {
                    setState(() => _isChosen = true);
                    OcptWorkspaceDrawerScope.entryPicked(context);
                  },
                  child: const Text("pick"),
                ),
                TextButton(
                  onPressed: () => OcptWorkspaceDrawerScope.entryPicked(context),
                  child: const Text("pick the same"),
                ),
              ],
            ),
          ),
    rightPanel: !_isRightOpen
        ? null
        : Column(
            children: [
              const Text("right panel"),
              TextButton(
                onPressed: () => setState(() => _isRightOpen = false),
                child: const Text("shut the inspector"),
              ),
            ],
          ),
    dockLayoutController: _controller,
    centre: Column(
      children: [
        Text(_isChosen ? "chosen" : "nothing chosen"),
        Text("left ${_isLeftOpen ? 'open' : 'closed'}"),
        TextButton(
          onPressed: () => setState(() => _isRightOpen = true),
          child: const Text("press a row"),
        ),
        TextButton(onPressed: () => setState(() => _isChosen = false), child: const Text("delete")),
        TextButton(onPressed: () => setState(() => _isChosen = true), child: const Text("reveal")),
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

/// Run the tests of the workspace shell on a phone.
void main() {
  /// Mount the harness on a window [width] wide, in a route pushed over a home page so that the
  /// system back has somewhere to go.
  Future<void> mount(
    WidgetTester tester, {
    double width = 390,
    bool isListFirst = false,
    bool startsChosen = false,
    bool startsOpen = true,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrapInApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  body: _ModeHarness(
                    isListFirst: isListFirst,
                    startsChosen: startsChosen,
                    startsOpen: startsOpen,
                  ),
                ),
              ),
            ),
            child: const Text("open the project"),
          ),
        ),
      ),
    );
    await tester.tap(find.text("open the project"));
    await tester.pumpAndSettle();
  }

  /// Read the localizations of the mounted shell.
  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Press the system back and settle.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// Open the left drawer from the toolbar.
  Future<void> openList(WidgetTester tester) =>
      tap(tester, find.byTooltip(trOf(tester).workspaceToggleLeftDockTooltip));

  group("a choice made in the list", () {
    testWidgets("closes the phone drawer and turns the flag of the mode off", (tester) async {
      await mount(tester);
      await openList(tester);
      expect(find.text("left panel"), findsOneWidget);

      await tap(tester, find.text("pick"));

      expect(find.text("left panel"), findsNothing);
      expect(find.text("chosen"), findsOneWidget);
      expect(find.text("left closed"), findsOneWidget);
    });

    testWidgets("leaves the column to come back once the window is wide", (tester) async {
      await mount(tester);
      await openList(tester);
      await tap(tester, find.text("pick"));

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("keeps a tablet drawer open", (tester) async {
      await mount(tester, width: 700);
      await openList(tester);

      await tap(tester, find.text("pick"));

      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("does nothing on a wide window", (tester) async {
      await mount(tester, width: 1200);

      await tap(tester, find.text("pick"));

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("left open"), findsOneWidget);
    });
  });

  group("a list-first mode", () {
    testWidgets("shows its list on the first frame while the centre is empty", (tester) async {
      await mount(tester, isListFirst: true);

      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("turns the flag of its list on when it is off", (tester) async {
      await mount(tester, isListFirst: true, startsOpen: false);

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("left open"), findsOneWidget);
    });

    testWidgets("shows its centre when something is chosen from the start", (tester) async {
      await mount(tester, isListFirst: true, startsChosen: true);

      expect(find.text("left panel"), findsNothing);
      expect(find.text("chosen"), findsOneWidget);
    });

    testWidgets("goes back to the list when the centre empties", (tester) async {
      await mount(tester, isListFirst: true, startsChosen: true);

      await tap(tester, find.text("delete"));

      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("leaves the list when the centre gets something to show", (tester) async {
      await mount(tester, isListFirst: true);
      expect(find.text("left panel"), findsOneWidget);
      // Reached under the drawer: what a request from elsewhere does.
      tester.widget<TextButton>(find.widgetWithText(TextButton, "reveal")).onPressed!();
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsNothing);
      expect(find.text("chosen"), findsOneWidget);
    });

    testWidgets("keeps its columns on a wide window", (tester) async {
      await mount(tester, width: 1200, isListFirst: true);

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
      expect(find.text("nothing chosen"), findsOneWidget);
    });

    testWidgets("gets its column back, with no drawer, once the window is wide", (tester) async {
      await mount(tester, isListFirst: true);

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
      expect(find.text("nothing chosen"), findsOneWidget);
    });

    testWidgets("shows its list when the window narrows to a phone", (tester) async {
      await mount(tester, width: 1200, isListFirst: true);

      tester.view.physicalSize = const Size(390, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsNothing);
    });
  });

  group("a right drawer opened over the list of a list-first mode", () {
    /// Open the right drawer from the toolbar.
    Future<void> toggleRight(WidgetTester tester) =>
        tap(tester, find.byTooltip(trOf(tester).workspaceToggleRightDockTooltip));

    for (final (exit, close) in <(String, Future<void> Function(WidgetTester))>[
      ("the system back", back),
      ("the toolbar toggle", toggleRight),
      ("the mode", (tester) => tap(tester, find.text("shut the inspector"))),
    ]) {
      testWidgets("gives the list back when $exit closes it on an empty centre", (tester) async {
        await mount(tester, isListFirst: true);
        await toggleRight(tester);
        expect(find.text("right panel"), findsOneWidget);
        expect(find.text("left panel"), findsNothing);

        await close(tester);

        expect(find.text("right panel"), findsNothing);
        expect(find.text("left panel"), findsOneWidget);
        expect(find.text("left open"), findsOneWidget);
      });
    }

    testWidgets("leaves the column of the list to come back once the window is wide", (
      tester,
    ) async {
      await mount(tester, isListFirst: true);
      await toggleRight(tester);

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("stays when the centre empties, the list showing after it", (tester) async {
      await mount(tester, isListFirst: true, startsChosen: true);
      await toggleRight(tester);
      tester.widget<TextButton>(find.widgetWithText(TextButton, "delete")).onPressed!();
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await back(tester);

      expect(find.text("left panel"), findsOneWidget);
    });
  });

  group("the system back", () {
    testWidgets("closes the right drawer", (tester) async {
      await mount(tester);
      await tap(tester, find.text("press a row"));
      expect(find.text("right panel"), findsOneWidget);

      await back(tester);

      expect(find.text("right panel"), findsNothing);
      expect(find.byType(OcptWorkspaceShell), findsOneWidget);
    });

    testWidgets("closes the left drawer", (tester) async {
      await mount(tester);
      await openList(tester);

      await back(tester);

      expect(find.text("left panel"), findsNothing);
      expect(find.byType(OcptWorkspaceShell), findsOneWidget);
    });

    testWidgets("leaves the page from the centre of a mode with no home list", (tester) async {
      await mount(tester);

      await back(tester);

      expect(find.byType(OcptWorkspaceShell), findsNothing);
    });

    testWidgets("opens the list from the centre of a list-first mode", (tester) async {
      await mount(tester, isListFirst: true, startsChosen: true);

      await back(tester);

      expect(find.text("left panel"), findsOneWidget);
      expect(find.byType(OcptWorkspaceShell), findsOneWidget);
    });

    testWidgets("leaves the page from the list of a list-first mode", (tester) async {
      await mount(tester, isListFirst: true);

      await back(tester);

      expect(find.byType(OcptWorkspaceShell), findsNothing);
    });

    testWidgets("closes one level at a time from a right drawer", (tester) async {
      await mount(tester, isListFirst: true, startsChosen: true);
      await tap(tester, find.text("press a row"));

      await back(tester);
      expect(find.text("right panel"), findsNothing);
      expect(find.text("left panel"), findsNothing);

      await back(tester);
      expect(find.text("left panel"), findsOneWidget);

      await back(tester);
      expect(find.byType(OcptWorkspaceShell), findsNothing);
    });

    testWidgets("closes a tablet drawer, then leaves", (tester) async {
      await mount(tester, width: 700, isListFirst: true);
      await openList(tester);

      await back(tester);
      expect(find.text("left panel"), findsNothing);

      await back(tester);
      expect(find.byType(OcptWorkspaceShell), findsNothing);
    });

    testWidgets("leaves at once on a wide window", (tester) async {
      await mount(tester, width: 1200);

      await back(tester);

      expect(find.byType(OcptWorkspaceShell), findsNothing);
    });
  });

  group("the toolbar back button", () {
    for (final state in ["centre", "list", "inspector"]) {
      testWidgets("leaves the page from the $state", (tester) async {
        await mount(tester, isListFirst: state == "list");
        if (state == "inspector") {
          await tap(tester, find.text("press a row"));
        }

        await tap(tester, find.byTooltip(trOf(tester).editorBackToProjectsTooltip));

        expect(find.byType(OcptWorkspaceShell), findsNothing);
      });
    }
  });
}
