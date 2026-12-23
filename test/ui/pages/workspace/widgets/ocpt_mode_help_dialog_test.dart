// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// The navigator of the test app, which the router pops the dialog off.
final _navigatorKey = GlobalKey<NavigatorState>();

/// A router manager that closes the route on top of the test navigator, and counts the pops.
class _PoppingRouterManager extends OcptRouterManager {
  /// The number of pops since the router was built.
  int popCount = 0;

  /// Count the pop and close the route on top.
  @override
  void pop<Y extends Object?>([Y? result]) {
    popCount++;
    _navigatorKey.currentState?.pop(result);
  }
}

/// The drawing of a page: a button that counts its taps, and a word.
class _Drawing extends StatelessWidget {
  /// The height of the drawing.
  final double height;

  /// Called when the button of the drawing is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _Drawing({required this.height, required this.onPressed});

  /// Build the drawing.
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Center(
      child: ElevatedButton(onPressed: onPressed, child: const Text('drawn button')),
    ),
  );
}

/// Run the tests of [OcptModeHelpDialog].
void main() {
  late _PoppingRouterManager router;
  var drawingTaps = 0;
  final automaticChanges = <bool>[];

  setUpAll(() {
    OcptGlobalManager.instance;
  });

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }

    router = _PoppingRouterManager();
    managers.registerSingleton<OcptRouterManager>(router);
    drawingTaps = 0;
    automaticChanges.clear();
  });

  /// The pages of the tests: [count] of them, the drawing [drawingHeight] high, or the drawing of
  /// each one as high as [heights] says.
  List<OcptModeHelpPage> pagesOf(int count, {double drawingHeight = 100, List<double>? heights}) =>
      [
        for (var index = 1; index <= count; index++)
          OcptModeHelpPage(
            drawing: _Drawing(
              height: heights == null ? drawingHeight : heights[index - 1],
              onPressed: () => drawingTaps++,
            ),
            title: 'Title $index',
            body: 'Body of the page $index. ${'It goes on and on. ' * 6}',
          ),
      ];

  /// Mount an app with a button opening the dialog over [pages], at [size] and [textScale].
  Future<void> open(
    WidgetTester tester, {
    int pageCount = 3,
    Size size = const Size(800, 900),
    double textScale = 1,
    double drawingHeight = 100,
    List<double>? heights,
    bool isAutomatic = true,
    bool isMotionReduced = false,
    ThemeData? theme,
    Locale locale = const Locale('en', 'GB'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: _navigatorKey,
        theme: theme,
        locale: locale,
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: isMotionReduced),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => OcptModeHelpDialog.show(
              context,
              pagesBuilder: (_) =>
                  pagesOf(pageCount, drawingHeight: drawingHeight, heights: heights),
              isAutomatic: isAutomatic,
              onAutomaticChanged: automaticChanges.add,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('the pages', () {
    testWidgets('open on the first page, with Skip and Next and no Previous', (tester) async {
      await open(tester);

      expect(find.text('Title 1'), findsOneWidget);
      expect(find.textContaining('Body of the page 1'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Previous'), findsNothing);
      expect(find.text('Done'), findsNothing);
    });

    testWidgets('Next and Previous turn the pages', (tester) async {
      await open(tester);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Title 2'), findsOneWidget);
      expect(find.text('Previous'), findsOneWidget);

      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Title 1'), findsOneWidget);
    });

    testWidgets('the last page offers Done in place of Next and Skip', (tester) async {
      await open(tester, pageCount: 2);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      expect(find.text('Skip'), findsNothing);
    });

    testWidgets('a swipe turns the page', (tester) async {
      await open(tester);

      await tester.fling(find.text('Title 1'), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();

      expect(find.text('Title 2'), findsOneWidget);

      await tester.fling(find.text('Title 2'), const Offset(400, 0), 1000);
      await tester.pumpAndSettle();

      expect(find.text('Title 1'), findsOneWidget);
    });

    testWidgets('the arrow keys turn the page', (tester) async {
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Title 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('Title 1'), findsOneWidget);
    });

    testWidgets('the position dots name the page for a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      expect(find.bySemanticsLabel('Page 1 of 3'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Page 2 of 3'), findsOneWidget);
      handle.dispose();
    });
  });

  group('the ways out', () {
    testWidgets('Skip closes the dialog through the router', (tester) async {
      await open(tester);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('Title 1'), findsNothing);
      expect(router.popCount, 1);
    });

    testWidgets('Done closes the dialog through the router', (tester) async {
      await open(tester, pageCount: 1);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Title 1'), findsNothing);
      expect(router.popCount, 1);
    });

    testWidgets('Escape closes the dialog through the router, once', (tester) async {
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Title 1'), findsNothing);
      expect(router.popCount, 1);
    });

    testWidgets('the back gesture closes the dialog', (tester) async {
      await open(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Title 1'), findsNothing);
    });

    testWidgets('the show future completes however the dialog closes', (tester) async {
      var isCompleted = false;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: _navigatorKey,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                await OcptModeHelpDialog.show(
                  context,
                  pagesBuilder: (_) => pagesOf(2),
                  isAutomatic: true,
                  onAutomaticChanged: (_) {},
                );
                isCompleted = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(isCompleted, isTrue);
    });
  });

  group('the checkbox', () {
    testWidgets('is unchecked while the help is automatic, and says so in words', (tester) async {
      await open(tester);

      expect(find.text("Don't show the help when a mode opens"), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });

    testWidgets('is checked when the help is not automatic', (tester) async {
      await open(tester, isAutomatic: false);

      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    });

    testWidgets('checking it turns the automatic help off at once, unchecking it back on', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(automaticChanges, [false]);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(automaticChanges, [false, true]);
    });

    testWidgets('the words next to it check it too', (tester) async {
      await open(tester);

      await tester.tap(find.text("Don't show the help when a mode opens"));
      await tester.pumpAndSettle();

      expect(automaticChanges, [false]);
    });
  });

  group('the drawing', () {
    testWidgets('answers no gesture and is left out of the semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      await tester.tap(find.text('drawn button'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(drawingTaps, 0);
      expect(find.bySemanticsLabel('drawn button'), findsNothing);
      handle.dispose();
    });

    testWidgets('cannot take the focus', (tester) async {
      await open(tester);

      for (var step = 0; step < 8; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
      }

      expect(drawingTaps, 0);
    });
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a phone on its side': Size(640, 360),
      'a tablet': Size(820, 1180),
      'a PC': Size(1600, 900),
    };

    for (final entry in sizes.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('${entry.key} at ${scale}x holds every page without overflow', (tester) async {
          await open(tester, size: entry.value, textScale: scale, drawingHeight: 320);

          for (var page = 0; page < 3; page++) {
            expect(tester.takeException(), isNull);
            // The buttons stay on screen, whatever the page.
            final button = find.text(page < 2 ? 'Next' : 'Done');
            expect(button, findsOneWidget);
            final bottom = tester.getBottomLeft(button).dy;
            expect(bottom, lessThanOrEqualTo(entry.value.height));
            expect(tester.getTopLeft(button).dy, greaterThanOrEqualTo(0));
            if (page < 2) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });

  /// The rectangle of the dialog's own surface, which the [Dialog] widget, as wide as the window,
  /// does not tell.
  Rect surfaceOf(WidgetTester tester) => tester.getRect(
    find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first,
  );

  /// The scroll extents of the pages themselves (the vertical scrollables under the pager).
  List<double> pageExtents(WidgetTester tester) => [
    for (final element
        in find.descendant(of: find.byType(PageView), matching: find.byType(Scrollable)).evaluate())
      if ((element as StatefulElement).state case final ScrollableState state)
        if (state.position.axis == Axis.vertical) state.position.maxScrollExtent,
  ];

  group('turning the pages', () {
    testWidgets('presses made while a page is still turning are not lost', (tester) async {
      await open(tester, pageCount: 4);

      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Title 4'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('quick presses of an arrow key are not lost either, nor Previous', (tester) async {
      await open(tester, pageCount: 4);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(find.text('Title 4'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();

      expect(find.text('Title 2'), findsOneWidget);
    });

    testWidgets('a key held down turns one page, not one per repeat', (tester) async {
      await open(tester, pageCount: 4);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(find.text('Title 2'), findsOneWidget);
    });

    testWidgets('a swipe goes on from the page it started on', (tester) async {
      await open(tester, pageCount: 4);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.fling(find.text('Title 2'), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Title 3'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Title 4'), findsOneWidget);
    });

    testWidgets('a turn held back by a touch skips no page at the next press', (tester) async {
      await open(tester, pageCount: 4);

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(PageView)));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(200, 0));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Title 1').hitTestable(), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Title 2').hitTestable(), findsOneWidget);
    });

    testWidgets('with reduced motion the page turns at once and the dots do not animate', (
      tester,
    ) async {
      await open(tester, isMotionReduced: true);

      await tester.tap(find.text('Next'));
      await tester.pump();

      expect(find.text('Title 2'), findsOneWidget);
      for (final dot in tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer))) {
        expect(dot.duration, Duration.zero);
      }
    });

    testWidgets('without it the dots animate', (tester) async {
      await open(tester);

      final durations = [
        for (final dot in tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer)))
          dot.duration,
      ];

      expect(durations, isNotEmpty);
      expect(durations, everyElement(isNot(Duration.zero)));
    });
  });

  group('for a screen reader', () {
    testWidgets('the title of the page is a header', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      expect(
        tester.getSemantics(find.text('Title 1')),
        matchesSemantics(label: 'Title 1', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('the position is a live region of its own, said again as the page turns', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);

      final position = tester.getSemantics(find.bySemanticsLabel('Page 1 of 3'));

      // Neither merged into the title above it nor into the checkbox under it.
      expect(position.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      expect(position.label, 'Page 1 of 3');
      expect(position.getSemanticsData().flagsCollection.isHeader, isFalse);
      handle.dispose();
    });
  });

  group('the height', () {
    testWidgets('is the same on every page, the buttons staying where they are', (tester) async {
      await open(tester, heights: [60, 260, 140], size: const Size(800, 1000));

      final heights = <double>[];
      final buttonTops = <double>[];
      for (var page = 0; page < 3; page++) {
        heights.add(tester.getSize(find.byType(PageView)).height);
        buttonTops.add(tester.getTopLeft(find.text(page < 2 ? 'Next' : 'Done')).dy);
        if (page < 2) {
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
        }
      }

      expect(heights.toSet(), hasLength(1));
      expect(buttonTops.toSet(), hasLength(1));
    });

    testWidgets('follows the tallest page, no more and no less', (tester) async {
      await open(tester, heights: [100, 100, 100], size: const Size(800, 1000));
      final short = tester.getSize(find.byType(PageView)).height;
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();

      await open(tester, heights: [100, 300, 100], size: const Size(800, 1000));
      final tall = tester.getSize(find.byType(PageView)).height;

      expect(tall - short, closeTo(200, 0.5));
    });

    testWidgets('is the content of the tallest page: no page scrolls, the dialog is not taller', (
      tester,
    ) async {
      await open(tester, heights: [60, 260, 140], size: const Size(800, 1000));

      for (var page = 0; page < 3; page++) {
        expect(pageExtents(tester), isNotEmpty);
        expect(pageExtents(tester), everyElement(0));
        if (page < 2) {
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
        }
      }
      expect(surfaceOf(tester).height, lessThan(700));
    });

    testWidgets('gives way to the window, where a page scrolls and the buttons stay in view', (
      tester,
    ) async {
      await open(tester, heights: [900, 900, 900], size: const Size(360, 640));

      expect(tester.getBottomLeft(find.text('Next')).dy, lessThanOrEqualTo(640));
      expect(tester.getSize(find.byType(Dialog)).height, lessThanOrEqualTo(640));
      expect(pageExtents(tester).any((extent) => extent > 0), isTrue);
    });
  });

  group('the dots', () {
    /// The contrast ratio of [foreground] over [background], as WCAG defines it.
    double contrast(Color foreground, Color background) {
      final lighter = foreground.computeLuminance() > background.computeLuminance()
          ? foreground
          : background;
      final darker = identical(lighter, foreground) ? background : foreground;

      return (lighter.computeLuminance() + 0.05) / (darker.computeLuminance() + 0.05);
    }

    for (final entry in {
      'dark': ocpt_theme.ocptTheme.darkThemeData,
      'light': ocpt_theme.ocptTheme.lightThemeData,
    }.entries) {
      testWidgets(
        'of the other pages stand out of the dialog by 3:1 at least, in the ${entry.key} theme',
        (tester) async {
          await open(tester, theme: entry.value);

          final surface = tester
              .widgetList<Material>(
                find.descendant(of: find.byType(Dialog), matching: find.byType(Material)),
              )
              .map((material) => material.color)
              .whereType<Color>()
              .first;
          final dots = tester
              .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
              .map((dot) => (dot.decoration! as BoxDecoration).color!)
              .toList();

          expect(dots, hasLength(3));
          // The page shown is a different colour from the others.
          expect(dots.first, isNot(dots.last));
          for (final dot in dots) {
            expect(contrast(dot, surface), greaterThanOrEqualTo(3));
          }
        },
      );
    }
  });

  group('the buttons', () {
    testWidgets('keep Skip apart on the left and Next on the right', (tester) async {
      await open(tester);

      final dialog = surfaceOf(tester);
      final skip = tester.getRect(find.widgetWithText(TextButton, 'Skip'));
      final next = tester.getRect(find.widgetWithText(FilledButton, 'Next'));

      expect(skip.left - dialog.left, lessThan(24));
      expect(dialog.right - next.right, lessThan(24));
      expect(skip.right, lessThan(next.left));
    });

    testWidgets('keep Previous and Done on the right on the last page, with no Skip', (
      tester,
    ) async {
      await open(tester, pageCount: 2);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      final dialog = surfaceOf(tester);
      final done = tester.getRect(find.widgetWithText(FilledButton, 'Done'));

      expect(find.text('Skip'), findsNothing);
      expect(dialog.right - done.right, lessThan(24));
    });
  });

  group('a window resized with the dialog open', () {
    /// Open the dialog on a window [width] wide, over three pages up to 600 px and four above.
    Future<void> openFollowingWidth(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: _navigatorKey,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          locale: const Locale('en', 'GB'),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptModeHelpDialog.show(
                context,
                pagesBuilder: (context) => pagesOf(MediaQuery.sizeOf(context).width <= 600 ? 3 : 4),
                isAutomatic: true,
                onAutomaticChanged: automaticChanges.add,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    /// Resize the window to [width] and let the dialog follow.
    Future<void> resize(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
    }

    testWidgets('gains a page without throwing', (tester) async {
      await openFollowingWidth(tester, 500);
      expect(find.text('Title 3'), findsNothing);

      await resize(tester, 700);

      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Title 4'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('loses a page while on the last one and ends on the new last page', (tester) async {
      await openFollowingWidth(tester, 700);
      for (var turn = 0; turn < 3; turn++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Title 4'), findsOneWidget);

      await resize(tester, 500);

      expect(tester.takeException(), isNull);
      expect(find.text('Title 3'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Next'), findsNothing);

      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Title 2'), findsOneWidget);
    });

    testWidgets('keeps the page shown, not its position, when a page is inserted before it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      OcptModeHelpPage page(String title) => OcptModeHelpPage(
        drawing: const SizedBox(height: 40),
        title: title,
        body: 'Body of $title',
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: _navigatorKey,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          locale: const Locale('en', 'GB'),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptModeHelpDialog.show(
                context,
                pagesBuilder: (context) => [
                  page('Typing'),
                  page('Block type'),
                  if (MediaQuery.sizeOf(context).width > 600) page('Notes'),
                  page('Find'),
                ],
                isAutomatic: true,
                onAutomaticChanged: automaticChanges.add,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      for (var turn = 0; turn < 2; turn++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Find'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);

      tester.view.physicalSize = const Size(640, 900);
      await tester.pumpAndSettle();

      expect(find.text('Find'), findsOneWidget);
      expect(find.text('Notes'), findsNothing);
      expect(find.text('Done'), findsOneWidget);

      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Notes'), findsOneWidget);
    });
  });

  testWidgets('speaks French', (tester) async {
    await open(tester, locale: const Locale('fr'));

    expect(find.text('Suivant'), findsOneWidget);
    expect(find.text('Passer'), findsOneWidget);
    expect(find.text("Ne plus afficher l'aide à l'ouverture des modes"), findsOneWidget);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();

    expect(find.text('Précédent'), findsOneWidget);
  });
}
