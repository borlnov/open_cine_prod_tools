// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_side_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// The size of a phone.
const _phone = Size(390, 844);

/// The size of a tablet held upright, which has the bottom bar.
const _portrait = Size(820, 1180);

/// The size of a window with the three columns.
const _wide = Size(1280, 800);

/// Run the scenarios of the help of the on-set mode, which drive the mode from outside through a
/// real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Seed a day with two shots, the first one being shot.
  Future<void> seedDay() async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
  }

  /// Seed a day, then mount the mode at [size] with the pointer metrics when [size] is wide.
  Future<void> open(WidgetTester tester, {Size size = _phone, bool hasDay = true}) async {
    if (hasDay) {
      await seedDay();
    }
    await harness.mount(
      tester,
      size: size,
      metrics: size.width >= 1100 ? OcptOnSetMetrics.pointer : OcptOnSetMetrics.touch,
    );
  }

  /// Let the help open by itself and wait for it.
  Future<void> openByItself(WidgetTester tester, {Size size = _phone}) async {
    await harness.propertiesManager.modeHelpAutomatic.store(true);
    await open(tester, size: size);
    await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
  }

  /// Open the help from the `⋮` menu of the toolbar.
  Future<void> openFromMenu(WidgetTester tester) async {
    await harness.tap(tester, find.byIcon(Icons.more_vert));
    await harness.tap(tester, find.text(harness.trOf(tester).modeHelpMenuEntry));
  }

  /// Read the modes this device saw the help of.
  Future<Set<OcptWorkspaceMode>> seen() async =>
      await harness.propertiesManager.modeHelpSeenModes.loadOrNull() ?? const {};

  /// Let the real event loop write what a closed help leaves behind, then read it.
  Future<Set<OcptWorkspaceMode>> seenAfterClosing(WidgetTester tester) async {
    await harness.pumpUntil(tester, () => true);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

    return seen();
  }

  group('the help opens by itself', () {
    testWidgets('the first time the mode is opened, once it is loaded', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await seedDay();
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(dialog, findsOneWidget);
      expect(find.text(harness.trOf(tester).onSetHelpShotTitle), findsOneWidget);
    });

    testWidgets('and not before the mode has finished loading', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await seedDay();
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.routerManager.isNavigatorMounted = true;

      await tester.pumpWidget(harness.wrap(harness.modeForTest()));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(dialog, findsNothing);

      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(dialog, findsOneWidget);
    });

    for (final way in <String, Future<void> Function(WidgetTester)>{
      'Skip': (tester) => harness.tap(tester, find.text(harness.trOf(tester).modeHelpSkipAction)),
      'Escape': (tester) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      },
      'the back gesture': (tester) async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
      'a tap outside': (tester) async {
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
      },
      'Done on the last page': (tester) async {
        final tr = harness.trOf(tester);
        for (var page = 0; page < 3; page++) {
          await harness.tap(tester, find.text(tr.modeHelpNextAction));
        }
        await harness.tap(tester, find.text(tr.modeHelpDoneAction));
      },
    }.entries) {
      testWidgets('closing it with ${way.key} marks the mode as seen: it does not open again', (
        tester,
      ) async {
        await openByItself(tester);
        expect(await seen(), isEmpty);

        await way.value(tester);

        expect(dialog, findsNothing);
        expect(await seenAfterClosing(tester), {OcptWorkspaceMode.onSet});

        // The next opening of the mode.
        await harness.mount(tester);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      });
    }

    testWidgets('the checkbox turns the automatic help off for every mode, at once', (
      tester,
    ) async {
      await openByItself(tester);

      await harness.tap(tester, find.byType(Checkbox));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

      expect(await harness.propertiesManager.modeHelpAutomatic.loadOrNull(), isFalse);

      await harness.tap(tester, find.byType(Checkbox));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

      expect(await harness.propertiesManager.modeHelpAutomatic.loadOrNull(), isTrue);
    });

    testWidgets('with the automatic help off, a mode never seen stays quiet', (tester) async {
      await open(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(await seen(), isEmpty);
    });

    testWidgets('a mode whose help was seen stays quiet, the others do not matter', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
      await open(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
    });

    testWidgets('another mode seen does not keep this one quiet', (tester) async {
      await harness.propertiesManager.modeHelpSeenModes.store({OcptWorkspaceMode.budget});
      await openByItself(tester);

      expect(dialog, findsOneWidget);
    });

    testWidgets('not under a read-only preview, which leaves the mode unseen', (tester) async {
      await seedDay();
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester, size: _portrait);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(await seen(), isEmpty);
    });

    testWidgets('not on a project with no shooting day, which leaves the mode unseen', (
      tester,
    ) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await open(tester, hasDay: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(find.text(harness.trOf(tester).onSetNoDayTitle), findsOneWidget);
      expect(dialog, findsNothing);
      expect(await seen(), isEmpty);
    });

    testWidgets('not over another dialog, which leaves the mode unseen', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await seedDay();
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.routerManager.isNavigatorMounted = true;
      await tester.pumpWidget(harness.wrap(harness.modeForTest()));
      // Another dialog is on screen by the time the mode has loaded.
      unawaited(
        showDialog<void>(
          context: onSetScenarioNavigatorKey.currentContext!,
          builder: (_) => const AlertDialog(content: Text('another dialog')),
        ),
      );
      await tester.pump();
      await harness.pumpUntil(
        tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(find.text('another dialog'), findsOneWidget);
      expect(dialog, findsNothing);
      expect(await seen(), isEmpty);
    });
  });

  group('the rule of when it may open by itself', () {
    test('needs a day, no sheet and no preview', () {
      bool may({bool isReadOnly = false, bool isSheetOpen = false, bool hasDay = true}) =>
          ocptOnSetCanOpenHelp(isReadOnly: isReadOnly, isSheetOpen: isSheetOpen, hasDay: hasDay);

      expect(may(), isTrue);
      expect(may(isReadOnly: true), isFalse);
      expect(may(isSheetOpen: true), isFalse);
      expect(may(hasDay: false), isFalse);
    });
  });

  group('the menu entry', () {
    testWidgets('is on the phone toolbar and opens the help whatever the preferences say', (
      tester,
    ) async {
      await harness.propertiesManager.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
      await open(tester);

      await openFromMenu(tester);

      expect(dialog, findsOneWidget);
      // The automatic help is off in the scenarios: the checkbox says so.
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    });

    testWidgets('is on the wide toolbar too, where the menu holds nothing else', (tester) async {
      await open(tester, size: _wide);

      await openFromMenu(tester);

      expect(dialog, findsOneWidget);
    });

    testWidgets('opens the help again on a mode seen, with the checkbox as stored', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.propertiesManager.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
      await open(tester);

      await openFromMenu(tester);

      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });

    testWidgets('is there under a read-only preview, which it never writes to', (tester) async {
      await seedDay();
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester, size: _portrait);

      await openFromMenu(tester);

      expect(dialog, findsOneWidget);
    });

    testWidgets('Escape closes the help only: a sheet open under it stays', (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);
      await openFromMenu(tester);
      expect(dialog, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);

      // The sheet still answers Escape once the help is gone.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text(tr.onSetSheetDayTitle), findsNothing);
    });

    testWidgets('the back gesture closes the help only, too', (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      await openFromMenu(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);
    });

    testWidgets('is offered on a project with no shooting day, which the screen does not talk of', (
      tester,
    ) async {
      await open(tester, hasDay: false);

      await openFromMenu(tester);

      expect(dialog, findsOneWidget);
    });
  });

  group('the pages', () {
    /// Read the title of the page shown.
    String titleShown(WidgetTester tester) {
      final tr = harness.trOf(tester);
      final titles = [
        tr.onSetHelpShotTitle,
        tr.onSetHelpTakeTitle,
        tr.onSetHelpBarTitle,
        tr.onSetHelpColumnsTitle,
        tr.onSetHelpDayTitle,
      ];

      return titles.singleWhere((title) => find.text(title).evaluate().isNotEmpty);
    }

    /// Turn to the next page.
    Future<void> next(WidgetTester tester) =>
        harness.tap(tester, find.text(harness.trOf(tester).modeHelpNextAction));

    testWidgets('are four, in the order of the shoot', (tester) async {
      await open(tester);
      await openFromMenu(tester);
      final tr = harness.trOf(tester);

      expect(titleShown(tester), tr.onSetHelpShotTitle);
      await next(tester);
      expect(titleShown(tester), tr.onSetHelpTakeTitle);
      await next(tester);
      expect(titleShown(tester), tr.onSetHelpBarTitle);
      await next(tester);
      expect(titleShown(tester), tr.onSetHelpDayTitle);
      expect(find.text(tr.modeHelpDoneAction), findsOneWidget);
    });

    testWidgets('draw the real widgets of the mode: the banner, the verdicts, the bar', (
      tester,
    ) async {
      await open(tester);
      await openFromMenu(tester);

      expect(find.descendant(of: dialog, matching: find.byType(OcptOnSetShotBanner)), findsOne);
      await next(tester);
      expect(
        find.descendant(of: dialog, matching: find.byType(OcptOnSetVerdictButton)),
        findsNWidgets(3),
      );
      expect(find.descendant(of: dialog, matching: find.byType(OcptOnSetCircledButton)), findsOne);
      await next(tester);
      expect(find.descendant(of: dialog, matching: find.byType(OcptOnSetBottomBar)), findsOne);
    });

    testWidgets('name the verdicts and the accesses with the words of the screen', (tester) async {
      await open(tester);
      await openFromMenu(tester);
      final tr = harness.trOf(tester);

      await next(tester);
      expect(find.textContaining(tr.onSetVerdictPartial), findsWidgets);
      expect(find.textContaining('first gesture saves the take'), findsOneWidget);
      await next(tester);
      for (final word in [
        tr.onSetTextAccess,
        tr.onSetContinuityAccess,
        tr.onSetTakesAccess,
        tr.onSetNextUpTitle,
      ]) {
        expect(find.textContaining(word), findsWidgets);
      }
    });

    for (final size in [_phone, _portrait]) {
      testWidgets('describe the bottom bar where there is one (${size.width.toInt()} wide)', (
        tester,
      ) async {
        await open(tester, size: size);
        await openFromMenu(tester);
        await next(tester);
        await next(tester);

        expect(titleShown(tester), harness.trOf(tester).onSetHelpBarTitle);
        expect(find.descendant(of: dialog, matching: find.byType(OcptOnSetBottomBar)), findsOne);
      });
    }

    testWidgets('describe the three columns on the wide layout, which has no bottom bar', (
      tester,
    ) async {
      await open(tester, size: _wide);
      await openFromMenu(tester);
      final tr = harness.trOf(tester);

      // The first page points at the column, not at a bar.
      expect(find.textContaining('column, on the left'), findsOneWidget);
      await next(tester);
      await next(tester);

      expect(titleShown(tester), tr.onSetHelpColumnsTitle);
      expect(find.descendant(of: dialog, matching: find.byType(OcptOnSetBottomBar)), findsNothing);
      expect(
        find.descendant(of: dialog, matching: find.byType(SegmentedButton<OcptOnSetSideSegment>)),
        findsOne,
      );
      expect(find.textContaining('There is no bottom bar'), findsOneWidget);
    });

    testWidgets('give no gesture to the drawings: nothing is written by touching them', (
      tester,
    ) async {
      await open(tester);
      await openFromMenu(tester);
      final tr = harness.trOf(tester);
      await next(tester);

      await tester.tap(
        find.descendant(of: dialog, matching: find.text(tr.onSetVerdictGood)),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: dialog, matching: find.text(tr.onSetTimerStart)),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(await harness.readTakes(), isEmpty);
    });

    testWidgets('are drawn as pictures: no touch, no focus, no semantics', (tester) async {
      await open(tester);
      await openFromMenu(tester);

      for (var page = 0; page < 4; page++) {
        final drawing = find.byType(OcptOnSetHelpScope);
        for (final wrapper in [
          find.byWidgetPredicate((widget) => widget is ExcludeSemantics && widget.excluding),
          find.byWidgetPredicate((widget) => widget is ExcludeFocus && widget.excluding),
          find.byWidgetPredicate((widget) => widget is IgnorePointer && widget.ignoring),
        ]) {
          expect(find.ancestor(of: drawing, matching: wrapper), findsWidgets);
        }
        if (page < 3) {
          await next(tester);
        }
      }
    });

    testWidgets('speak French, with a séquence and never a scène', (tester) async {
      harness.locale = const Locale('fr');
      addTearDown(() => harness.locale = null);
      await open(tester);
      await openFromMenu(tester);

      expect(find.text('Le plan en cours'), findsOneWidget);
      await next(tester);
      expect(find.text('Noter une prise'), findsOneWidget);
      await next(tester);
      expect(find.text('La barre du bas'), findsOneWidget);
      await next(tester);
      expect(find.text('La journée, votre rôle et la taille du texte'), findsOneWidget);
      expect(find.textContaining('scène'), findsNothing);
    });
  });

  testWidgets('the words follow the text size of the mode, never under the one of the system', (
    tester,
  ) async {
    Future<double?> scaleOfWords({required double system, required OcptOnSetTextSize size}) async {
      late List<OcptModeHelpPage> pages;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(system)),
            child: Builder(
              builder: (context) {
                pages = ocptOnSetHelpPagesOf(
                  context,
                  metrics: OcptOnSetMetrics.touch,
                  textSize: size,
                  role: OcptOnSetRole.scriptSupervisor,
                  dayNumber: 1,
                );

                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      return pages.map((page) => page.textScaler?.scale(1)).toSet().single;
    }

    expect(await scaleOfWords(system: 1, size: OcptOnSetTextSize.extraLarge), 1.3);
    expect(await scaleOfWords(system: 2, size: OcptOnSetTextSize.extraLarge), isNull);
    expect(await scaleOfWords(system: 1, size: OcptOnSetTextSize.normal), isNull);
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a phone on its side': Size(640, 360),
      'a tablet': Size(1024, 768),
      'a PC': Size(1600, 900),
    };

    for (final entry in sizes.entries) {
      for (final (locale, role) in [
        for (final locale in const [Locale('en', 'GB'), Locale('fr')])
          for (final role in const [
            OcptOnSetRole.scriptSupervisor,
            OcptOnSetRole.director,
            OcptOnSetRole.setAndProps,
          ])
            (locale, role),
      ]) {
        testWidgets('${entry.key}, at the largest text sizes, holds the four pages of the '
            '${role.name} in $locale', (tester) async {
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
                    pagesBuilder: (context) => ocptOnSetHelpPagesOf(
                      context,
                      metrics: entry.value.width >= 1100
                          ? OcptOnSetMetrics.pointer
                          : OcptOnSetMetrics.touch,
                      textSize: OcptOnSetTextSize.extraLarge,
                      role: role,
                      dayNumber: 12,
                    ),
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

          for (var page = 0; page < 4; page++) {
            expect(tester.takeException(), isNull);
            final button = find.text(page < 3 ? tr.modeHelpNextAction : tr.modeHelpDoneAction);
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            expect(tester.getTopLeft(button).dy, greaterThanOrEqualTo(0));
            if (page < 3) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
