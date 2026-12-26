// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_set_picker_popover.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_tag_popover.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

/// Set the window of [tester] to [size].
void _setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Wrap [body] in a localised app.
Widget _wrap(Widget body) => MaterialApp(
  locale: const Locale('en', 'GB'),
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: body),
);

/// A set picker offering one location to create a set in.
Widget _setPicker({void Function(String, String?)? onCreate}) => OcptBreakdownSetPickerPopover(
  defaultName: 'Kitchen',
  sets: const [],
  locationNameById: const {},
  sceneId: 'scene-1',
  suggestedSetId: null,
  locations: const [('location-1', 'House')],
  onSetLinked: (_) {},
  onSetCreationRequested: onCreate ?? (_, _) {},
);

/// Run the tests of the popovers of the breakdown, a sheet on a phone.
void main() {
  final sheet = find.byKey(const ValueKey('popup-sheet'));

  /// Mount the word "crown" at [left], [top] with its popover open, recording what it asks.
  Future<List<String>> mountTag(
    WidgetTester tester, {
    required Size size,
    double left = 0,
    double top = 0,
  }) async {
    _setWindow(tester, size);
    final asked = <String>[];
    var isOpen = true;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) {
            void close() {
              asked.add('close');
              setState(() => isOpen = false);
            }

            final word = const Text('crown');

            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  child: !isOpen
                      ? word
                      : OcptBreakdownTagPopoverAnchor(
                          onClose: close,
                          popover: OcptBreakdownTagPopover(
                            taggedText: 'crown',
                            candidates: const [],
                            onCandidateSelected: (_) {},
                            onCategorySelected: (category, name) {
                              asked.add('${category.name} $name');
                              setState(() => isOpen = false);
                            },
                            locations: const [],
                            onSetCreationSelected: (_, _) {},
                            onOpenInResourcesRequested: () {},
                            onClose: close,
                          ),
                          child: word,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    return asked;
  }

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(Scaffold)));

  testWidgets('the tag popover is a sheet on a phone, and answers as the popover does', (
    tester,
  ) async {
    final asked = await mountTag(tester, size: const Size(390, 844), left: 300, top: 700);

    expect(sheet, findsOneWidget);
    expect(find.text('"crown"'), findsOneWidget);
    expect(find.text(trOf(tester).breakdownPopoverFooterHint), findsOneWidget);
    expect(tester.getRect(sheet).bottom, 844);
    expect(tester.getRect(sheet).width, 390);

    await tester.tap(find.text(ocptElementCategoryLabel(trOf(tester), OcptElementCategory.prop)));
    await tester.pumpAndSettle();
    expect(asked, ['prop crown']);
    expect(sheet, findsNothing);
  });

  testWidgets('a tap on the scrim, a drag of the header and the back close the tag sheet', (
    tester,
  ) async {
    var asked = await mountTag(tester, size: const Size(390, 844));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(asked, ['close']);

    await tester.pumpWidget(const SizedBox());
    asked = await mountTag(tester, size: const Size(390, 844));
    await tester.drag(find.text('"crown"'), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(asked, ['close']);

    await tester.pumpWidget(const SizedBox());
    asked = await mountTag(tester, size: const Size(390, 844));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(asked, ['close']);
  });

  testWidgets('the tag sheet rises above the keyboard and keeps the text across the width', (
    tester,
  ) async {
    await mountTag(tester, size: const Size(390, 844));
    await tester.enterText(find.byType(TextField), 'gold crown');
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    expect(tester.getRect(sheet).bottom, 844 - 336);
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = FakeViewPadding.zero;
    _setWindow(tester, const Size(844, 390));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.text('gold crown'), findsOneWidget);

    _setWindow(tester, const Size(390, 844));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(find.text('gold crown'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(650, 700), const Size(1200, 300)]) {
    for (final corner in [Offset.zero, Offset(size.width - 40, size.height - 20)]) {
      testWidgets('the tag popover stays inside a $size window from $corner', (tester) async {
        await mountTag(tester, size: size, left: corner.dx, top: corner.dy);

        expect(sheet, findsNothing);
        final rect = tester.getRect(find.byType(OcptBreakdownTagPopover));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      });
    }
  }

  testWidgets('the set picker is a sheet on a phone, and answers as the popover does', (
    tester,
  ) async {
    _setWindow(tester, const Size(390, 844));
    final created = <String>[];
    await tester.pumpWidget(_wrap(_setPicker(onCreate: (name, id) => created.add('$name $id'))));
    await tester.tap(find.byType(Chip));
    await tester.pumpAndSettle();

    expect(sheet, findsOneWidget);
    final tr = trOf(tester);
    await tester.tap(find.text(tr.breakdownSceneInspectorCreateSetInOption('House')));
    await tester.pumpAndSettle();
    expect(created, ['Kitchen location-1']);
    expect(sheet, findsNothing);
  });

  for (final corner in [Offset.zero, const Offset(600, 460)]) {
    testWidgets('the set picker stays inside a 700 by 500 window from $corner', (tester) async {
      _setWindow(tester, const Size(700, 500));
      await tester.pumpWidget(
        _wrap(
          Stack(
            children: [Positioned(left: corner.dx, top: corner.dy, child: _setPicker())],
          ),
        ),
      );
      await tester.tap(find.byType(Chip));
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      final rect = tester.getRect(
        find.ancestor(of: find.byType(TextField), matching: find.byType(Material)).first,
      );
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(700));
      expect(rect.bottom, lessThanOrEqualTo(500));
    });
  }

  testWidgets('the tag popover is placed again inside a resized window', (tester) async {
    _setWindow(tester, const Size(390, 844));
    await tester.pumpWidget(
      _wrap(
        Align(
          alignment: Alignment.bottomCenter,
          child: OcptBreakdownTagPopoverAnchor(
            onClose: () {},
            popover: OcptBreakdownTagPopover(
              taggedText: 'crown',
              candidates: const [],
              onCandidateSelected: (_) {},
              onCategorySelected: (_, _) {},
              locations: const [],
              onSetCreationSelected: (_, _) {},
              onOpenInResourcesRequested: () {},
              onClose: () {},
            ),
            child: const Text('crown'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    _setWindow(tester, const Size(844, 390));
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byType(OcptBreakdownTagPopover));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(390));
  });

  testWidgets('the open set picker comes back with its chip scrolled back', (tester) async {
    _setWindow(tester, const Size(390, 844));
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      _wrap(
        ListView(
          controller: scroll,
          children: [_setPicker(), for (var i = 0; i < 100; i++) const SizedBox(height: 100)],
        ),
      ),
    );
    await tester.tap(find.byType(Chip));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Cellar');

    // A focused field keeps its row alive by itself: leave it, as closing the keyboard does.
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();

    scroll.jumpTo(5000);
    await tester.pumpAndSettle();
    scroll.jumpTo(0);
    await tester.pumpAndSettle();

    expect(sheet, findsOneWidget);
    expect(find.text('Cellar'), findsOneWidget);
  });

  testWidgets('the set picker of the inspector keeps its text across the phone width', (
    tester,
  ) async {
    _setWindow(tester, const Size(390, 844));
    var isRightOpen = false;
    final controller = OcptWorkspaceDockLayoutController(
      leftFraction: OcptWorkspaceDock.leftDefaultFraction,
      rightFraction: OcptWorkspaceDock.rightDefaultFraction,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => OcptWorkspaceShell(
            title: 'Movie',
            isDirty: false,
            onBack: () {},
            isRightDockOpen: isRightOpen,
            onToggleRightDock: () => setState(() => isRightOpen = !isRightOpen),
            rightPanel: isRightOpen ? ListView(children: [_setPicker()]) : null,
            dockLayoutController: controller,
            centre: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip(trOf(tester).workspaceToggleRightDockTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Chip));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Cellar');

    for (final size in const [Size(700, 844), Size(390, 844), Size(1200, 844)]) {
      _setWindow(tester, size);
      await tester.pumpAndSettle();
      expect(find.text('Cellar'), findsOneWidget, reason: '$size');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('over the inspector sheet, the back closes the picker only', (tester) async {
    _setWindow(tester, const Size(390, 844));
    var isRightOpen = false;
    final controller = OcptWorkspaceDockLayoutController(
      leftFraction: OcptWorkspaceDock.leftDefaultFraction,
      rightFraction: OcptWorkspaceDock.rightDefaultFraction,
    );
    addTearDown(controller.dispose);
    final keyboard = ValueNotifier(false);
    addTearDown(keyboard.dispose);
    await tester.pumpWidget(
      _wrap(
        ValueListenableBuilder(
          valueListenable: keyboard,
          builder: (context, isOpen, child) =>
              OcptWorkspaceKeyboardScope(isOpen: isOpen, child: child!),
          child: StatefulBuilder(
            builder: (context, setState) => OcptWorkspaceShell(
              title: 'Movie',
              isDirty: false,
              onBack: () {},
              isRightDockOpen: isRightOpen,
              onToggleRightDock: () => setState(() => isRightOpen = !isRightOpen),
              rightPanel: isRightOpen ? ListView(children: [_setPicker()]) : null,
              dockLayoutController: controller,
              centre: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip(trOf(tester).workspaceToggleRightDockTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Chip));
    await tester.pumpAndSettle();
    final inspector = find.byKey(const Key('workspace-sheet'));
    expect(sheet, findsOneWidget);

    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    keyboard.value = true;
    await tester.pumpAndSettle();
    expect(inspector, findsOneWidget, reason: 'the popup is not the centre');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(inspector, findsOneWidget);
    expect(OcptPopupSheet.isOverlayOpen, isFalse);
  });
}
