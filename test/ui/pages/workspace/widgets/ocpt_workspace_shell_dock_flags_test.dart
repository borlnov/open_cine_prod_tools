// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';

import 'ocpt_workspace_shell_test_doubles.dart';

/// A mode as the shell sees it: two dock flags it owns, which the toggles flip and which a button
/// of its centre turns on by itself, as a press on a row does.
class _ModeHarness extends StatefulWidget {
  /// The dock flags the mode starts with.
  final bool startsOpen;

  /// Whether the right dock starts open too, which is [startsOpen] unless a mode opens only its
  /// left dock by default.
  final bool? rightStartsOpen;

  /// Whether the mode answers the shell's restoring of its right dock by leaving it closed.
  final bool leavesRightClosedWhenRestored;

  /// Class constructor
  const _ModeHarness({
    this.startsOpen = false,
    this.rightStartsOpen,
    this.leavesRightClosedWhenRestored = false,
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

  /// Whether the mode's left dock is open.
  late bool _isLeftOpen = widget.startsOpen;

  /// Whether the mode's right dock is open.
  late bool _isRightOpen = widget.rightStartsOpen ?? widget.startsOpen;

  /// Build the shell around two panels and a centre that can open each dock.
  @override
  Widget build(BuildContext context) => OcptWorkspaceShell(
    title: "My Movie",
    isDirty: false,
    onBack: () {},
    isLeftDockOpen: _isLeftOpen,
    onToggleLeftDock: () => setState(() => _isLeftOpen = !_isLeftOpen),
    isRightDockOpen: _isRightOpen,
    onToggleRightDock: () => setState(() => _isRightOpen = !_isRightOpen),
    onRightDockRestoredByWidth: widget.leavesRightClosedWhenRestored ? () {} : null,
    leftPanel: _isLeftOpen ? const Text("left panel") : null,
    rightPanel: _isRightOpen ? const Text("right panel") : null,
    dockLayoutController: _controller,
    centre: Column(
      children: [
        Text("left ${_isLeftOpen ? 'open' : 'closed'}"),
        Text("right ${_isRightOpen ? 'open' : 'closed'}"),
        TextButton(
          onPressed: () => setState(() => _isRightOpen = true),
          child: const Text("press a row"),
        ),
        TextButton(
          onPressed: () => setState(() => _isLeftOpen = true),
          child: const Text("press a sequence"),
        ),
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

/// Run the tests of the dock flags a compact drawer keeps in step with.
void main() {
  /// Mount the harness on a window [width] wide.
  Future<void> mount(
    WidgetTester tester,
    double width, {
    bool startsOpen = false,
    bool? rightStartsOpen,
    bool leavesRightClosedWhenRestored = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrapInApp(
        _ModeHarness(
          startsOpen: startsOpen,
          rightStartsOpen: rightStartsOpen,
          leavesRightClosedWhenRestored: leavesRightClosedWhenRestored,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group("a compact drawer closed again", () {
    testWidgets("by the scrim leaves the right dock closed, so the next press opens it", (
      tester,
    ) async {
      await mount(tester, 700);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await tester.tapAt(const Offset(30, 600));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("by the toolbar button leaves the right dock closed, so the next press opens it", (
      tester,
    ) async {
      await mount(tester, 700);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("by the scrim leaves the left dock closed, so the next press opens it", (
      tester,
    ) async {
      await mount(tester, 700);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);

      await tester.tapAt(const Offset(690, 600));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsNothing);
      expect(find.text("left closed"), findsOneWidget);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("by the toolbar button leaves the left dock closed, so the next press opens it", (
      tester,
    ) async {
      await mount(tester, 700);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("left closed"), findsOneWidget);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets(
      "a mode that defaults its docks to open still starts closed, and a toggle opens one",
      (tester) async {
        await mount(tester, 700, startsOpen: true);
        final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

        expect(find.text("right panel"), findsNothing);

        await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsOneWidget);

        await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsNothing);
        expect(find.text("right closed"), findsOneWidget);

        await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsOneWidget);
      },
    );
  });

  group("a compact drawer replaced by the other", () {
    testWidgets("leaves the right dock closed, so the next press on a row opens it again", (
      tester,
    ) async {
      await mount(tester, 700);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);
      expect(find.text("left open"), findsOneWidget);

      await tester.tapAt(const Offset(690, 600));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsNothing);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("leaves the left dock closed, so the next press on a sequence opens it again", (
      tester,
    ) async {
      await mount(tester, 700);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("right open"), findsOneWidget);

      await tester.tapAt(const Offset(30, 600));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsNothing);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("with both docks on from the start ends with the one shown on, in both orders", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("left open"), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
      expect(find.text("right open"), findsOneWidget);
      expect(find.text("left closed"), findsOneWidget);
    });
  });

  group("a mode whose docks are on by default", () {
    testWidgets("opens the left drawer on its first own opening at a compact width", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);
      expect(find.text("left panel"), findsNothing);
      expect(find.text("right panel"), findsNothing);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
    });

    testWidgets("opens the right drawer on its first own opening at a compact width", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("gets both columns back once the window is wide", (tester) async {
      await mount(tester, 700, startsOpen: true);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();

      expect(find.text("left open"), findsOneWidget);
      expect(find.text("right open"), findsOneWidget);
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("leaves a left dock the user closed at a compact width closed once wide", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsNothing);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();

      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("left panel"), findsNothing);
      expect(find.text("right open"), findsOneWidget);
    });

    testWidgets("leaves a left dock the scrim closed at a compact width closed once wide", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(690, 600));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsNothing);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();

      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("left panel"), findsNothing);
    });

    testWidgets("narrowed from wide turns off the docks no drawer shows, and restores them", (
      tester,
    ) async {
      await mount(tester, 1400, startsOpen: true);
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);
      expect(find.text("left panel"), findsNothing);
      expect(find.text("right panel"), findsNothing);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left open"), findsOneWidget);
      expect(find.text("right open"), findsOneWidget);
    });

    testWidgets("narrowed again after a widening shows no drawer, both docks on by default", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true);
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsNothing);
      expect(find.text("right panel"), findsNothing);
      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await tester.tapAt(const Offset(30, 600));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);
    });

    testWidgets("narrowed again after a widening shows no drawer, left dock on by default", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true, rightStartsOpen: false);
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();

      expect(find.text("left panel"), findsNothing);
      expect(find.text("left closed"), findsOneWidget);

      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      await tester.tapAt(const Offset(690, 600));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left closed"), findsOneWidget);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left closed"), findsOneWidget);
    });

    testWidgets("a restoring the mode leaves unanswered does not swallow its next opening", (
      tester,
    ) async {
      await mount(tester, 700, startsOpen: true, leavesRightClosedWhenRestored: true);
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();

      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("narrowed from wide lets the right dock open on a press on a row", (tester) async {
      await mount(tester, 1400, startsOpen: true);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
    });
  });

  group("crossing the width of the compact drawers", () {
    testWidgets("with a drawer open keeps its dock open as a column", (tester) async {
      await mount(tester, 700);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      expect(find.text("right panel"), findsOneWidget);
      expect(find.text("right open"), findsOneWidget);
    });

    testWidgets("after the drawer was closed leaves the dock closed as a column", (tester) async {
      await mount(tester, 700);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(30, 600));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpAndSettle();

      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);
    });

    testWidgets(
      "from a wide window with the dock open hides it, and a press on a row opens its drawer",
      (tester) async {
        await mount(tester, 1200);
        await tester.tap(find.text("press a row"));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsOneWidget);

        tester.view.physicalSize = const Size(700, 900);
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsNothing);
        expect(find.text("right closed"), findsOneWidget);

        await tester.tap(find.text("press a row"));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsOneWidget);

        await tester.tapAt(const Offset(30, 600));
        await tester.pumpAndSettle();
        expect(find.text("right panel"), findsNothing);
        expect(find.text("right closed"), findsOneWidget);
      },
    );
  });

  group("a drawer opened at a compact width", () {
    testWidgets("is no drawer when the window narrows again after a widening", (tester) async {
      await mount(tester, 700);
      await tester.tap(find.text("press a sequence"));
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left open"), findsOneWidget);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsNothing);
      expect(find.text("right panel"), findsNothing);
      expect(find.text("left closed"), findsOneWidget);
      expect(find.text("right closed"), findsOneWidget);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("left panel"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
    });

    testWidgets("does not come back over the centre for the right dock either", (tester) async {
      await mount(tester, 700);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();

      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);
    });
  });

  group("a dock opened while the window is wide", () {
    testWidgets("is no drawer once the window narrows, and its next opening is one", (
      tester,
    ) async {
      await mount(tester, 1400);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);
      await tester.tapAt(const Offset(30, 600));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();
      expect(find.text("right closed"), findsOneWidget);
    });

    testWidgets("comes back as a column when the window widens again", (tester) async {
      await mount(tester, 1400);
      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1400, 900);
      await tester.pumpAndSettle();

      expect(find.text("right open"), findsOneWidget);
      expect(find.text("right panel"), findsOneWidget);
    });
  });

  group("a wide window", () {
    testWidgets("keeps its persistent docks, opened and closed by the toggles alone", (
      tester,
    ) async {
      await mount(tester, 1200);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceShell)));

      await tester.tap(find.text("press a row"));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
      await tester.pumpAndSettle();
      expect(find.text("right panel"), findsNothing);
      expect(find.text("right closed"), findsOneWidget);
    });
  });
}
