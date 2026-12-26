// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_popover.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_popover_placement.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// The size of the window in these tests.
const _window = Size(800, 700);

/// Run the tests of the popover of a conflicting passage.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late StubConflictsBloc bloc;
  late FocusNode fieldFocus;

  setUp(() => fieldFocus = FocusNode());

  tearDown(() => fieldFocus.dispose());

  /// Mount a button opening the popover next to [anchor], over the stub bloc.
  Future<void> pumpHost(
    WidgetTester tester, {
    required Rect anchor,
    bool isHostShown = true,
    Size window = _window,
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [testConflictGroup()]));

    await tester.pumpWidget(
      BlocProvider<OcptConflictsBloc>.value(
        value: bloc,
        child: MaterialApp(
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Scaffold(
            body: isHostShown
                ? OcptConflictPopoverHost(
                    child: Builder(
                      builder: (context) => Column(
                        children: [
                          TextField(focusNode: fieldFocus),
                          TextButton(
                            onPressed: () =>
                                OcptConflictPopoverHost.maybeOf(context)
                                    ?.show(groupId: 'conflict-1', anchor: anchor),
                            child: const Text('open'),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Tr tr(WidgetTester tester) => Tr.of(tester.element(find.byType(Scaffold)));

  testWidgets('shows the same card, without its place', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);

    expect(find.text(tr(tester).conflictPopoverTitle), findsOneWidget);
    expect(find.text(tr(tester).conflictActionKeep), findsOneWidget);
    expect(find.text(tr(tester).conflictsLocationScreenplayPassage(4)), findsNothing);
    expect(find.textContaining(tr(tester).conflictKeptInTextLabel), findsOneWidget);
  });

  testWidgets('closes by itself once the conflict is no longer open', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);
    expect(find.byType(OcptConflictPopover), findsOneWidget);

    bloc.seed(
      testConflictsState(
        groups: [
          testConflictGroup(decisions: [testDecision()]),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
  });

  testWidgets('opens below the passage when there is room', (tester) async {
    const anchor = Rect.fromLTWH(20, 100, 3, 80);
    await pumpHost(tester, anchor: anchor);
    await open(tester);

    final box = tester.getRect(find.byType(OcptConflictPopover));
    expect(box.top, greaterThanOrEqualTo(anchor.bottom));
  });

  testWidgets('opens above the passage when there is no room below', (tester) async {
    const anchor = Rect.fromLTWH(20, 560, 3, 120);
    await pumpHost(tester, anchor: anchor);
    await open(tester);

    final box = tester.getRect(find.byType(OcptConflictPopover));
    expect(box.bottom, lessThanOrEqualTo(anchor.top));
  });

  testWidgets('opens beside a passage too tall for either', (tester) async {
    const anchor = Rect.fromLTWH(20, 10, 3, 680);
    await pumpHost(tester, anchor: anchor);
    await open(tester);

    final box = tester.getRect(find.byType(OcptConflictPopover));
    expect(box.left, greaterThanOrEqualTo(anchor.right));
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.bottom, lessThanOrEqualTo(_window.height));
  });

  testWidgets('Escape closes it', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
  });

  testWidgets('Escape closes it over a field that holds the focus, and gives it back', (
    tester,
  ) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    fieldFocus.requestFocus();
    await tester.pump();
    expect(fieldFocus.hasFocus, isTrue);
    await open(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
    expect(fieldFocus.hasFocus, isTrue);
  });

  testWidgets('a click outside closes it', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);

    await tester.tapAt(const Offset(700, 650));
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
  });

  testWidgets('the system back button closes it and stays on the page', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('goes with the editor it is mounted around', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);
    expect(find.byType(OcptConflictPopover), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictPopover), findsNothing);
  });

  testWidgets('the first click inside the edit dialog opened from it works', (tester) async {
    await pumpHost(tester, anchor: const Rect.fromLTWH(20, 100, 3, 80));
    await open(tester);

    await tester.tap(find.text(tr(tester).conflictActionEdit));
    await tester.pumpAndSettle();
    expect(find.text(tr(tester).conflictEditTitle), findsOneWidget);

    // The very first click in the dialog: copying a version into the result.
    await tester.tap(find.text(tr(tester).conflictEditCopyToResult).last);
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Marc hesitates, then enters.'), findsOneWidget);
  });

  group('on a phone', () {
    const phone = Size(390, 844);
    final sheet = find.byKey(const ValueKey('popup-sheet'));
    const anchor = Rect.fromLTWH(20, 100, 3, 80);

    testWidgets('is a sheet at the bottom, with the same card', (tester) async {
      await pumpHost(tester, anchor: anchor, window: phone);
      await open(tester);

      expect(sheet, findsOneWidget);
      expect(tester.getRect(sheet).bottom, phone.height);
      expect(find.text(tr(tester).conflictActionKeep), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (name, close) in <(String, Future<void> Function(WidgetTester))>[
      ('the scrim', (tester) async => tester.tapAt(const Offset(10, 10))),
      (
        'a drag of its title',
        (tester) async =>
            tester.drag(find.text(tr(tester).conflictPopoverTitle), const Offset(0, 200)),
      ),
      ('the system back', (tester) async => tester.binding.handlePopRoute()),
      ('Escape', (tester) async => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
    ]) {
      testWidgets('closes by $name', (tester) async {
        await pumpHost(tester, anchor: anchor, window: phone);
        await open(tester);

        await close(tester);
        await tester.pumpAndSettle();

        expect(find.byType(OcptConflictPopover), findsNothing);
        expect(find.text('open'), findsOneWidget);
      });
    }

    testWidgets('hides while the edit dialog is open over it', (tester) async {
      await pumpHost(tester, anchor: anchor, window: phone);
      await open(tester);

      await tester.tap(find.text(tr(tester).conflictActionEdit));
      await tester.pumpAndSettle();
      expect(find.text(tr(tester).conflictEditTitle), findsOneWidget);
      expect(sheet, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('ocptPlaceConflictPopover', () {
    const bounds = Size(800, 600);
    const size = Size(340, 300);

    test('prefers below, then above, then beside', () {
      final below = ocptPlaceConflictPopover(
        anchor: const Rect.fromLTWH(20, 50, 3, 100),
        bounds: bounds,
        size: size,
      );
      final above = ocptPlaceConflictPopover(
        anchor: const Rect.fromLTWH(20, 400, 3, 100),
        bounds: bounds,
        size: size,
      );
      final beside = ocptPlaceConflictPopover(
        anchor: const Rect.fromLTWH(20, 10, 3, 580),
        bounds: bounds,
        size: size,
      );

      expect(below.side, OcptConflictPopoverSide.below);
      expect(above.side, OcptConflictPopoverSide.above);
      expect(beside.side, OcptConflictPopoverSide.beside);
    });

    test('goes to the left of a passage with no room on its right', () {
      final placed = ocptPlaceConflictPopover(
        anchor: const Rect.fromLTWH(700, 10, 3, 580),
        bounds: bounds,
        size: size,
      );

      expect(placed.side, OcptConflictPopoverSide.beside);
      expect(placed.offset.dx + size.width, lessThanOrEqualTo(700));
    });
  });
}
