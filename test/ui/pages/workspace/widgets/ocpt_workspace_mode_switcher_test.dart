// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_more_modes_sheet.dart';

import '../../../widgets/ocpt_popup_dialog_test_doubles.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve (the switcher's own
/// labels and tooltips read them).
Widget _wrapInApp(Widget child, {PoppingRouterManager? router, double textScale = 1}) =>
    MaterialApp(
      navigatorKey: router?.navigator,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(body: child),
    );

/// Build a switcher, on the screenplay and in the classic phone order unless told otherwise.
Widget _switcher({
  OcptWorkspaceMode activeMode = OcptWorkspaceMode.screenplay,
  ValueChanged<OcptWorkspaceMode>? onModeSelected,
  List<OcptWorkspaceMode> phoneModeOrder = ocptClassicPhoneModeOrder,
  Map<OcptWorkspaceMode, int> openConflictCounts = const {},
  VoidCallback? onPhoneModeOrderRequested,
}) => OcptWorkspaceModeSwitcher(
  activeMode: activeMode,
  onModeSelected: onModeSelected ?? (_) {},
  phoneModeOrder: phoneModeOrder,
  openConflictCounts: openConflictCounts,
  onPhoneModeOrderRequested: onPhoneModeOrderRequested ?? () {},
);

/// The entries of the bar, in the order they are drawn.
final _entries = find.descendant(
  of: find.byType(OcptWorkspaceModeSwitcher),
  matching: find.byType(InkWell),
);

/// Get the text of every label of the bar, from the left.
List<String> _labels(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: find.byType(OcptWorkspaceModeSwitcher), matching: find.byType(Text)),
  ))
    text.data!,
];

/// Run the tests of [OcptWorkspaceModeSwitcher].
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  testWidgets('shows exactly one entry per workspace mode', (tester) async {
    await tester.pumpWidget(_wrapInApp(_switcher()));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));

    expect(find.text(tr.workspaceModeScreenplay), findsOneWidget);
    expect(find.text(tr.workspaceModeBreakdown), findsOneWidget);
    expect(find.text(tr.workspaceModeShotList), findsOneWidget);
    expect(find.text(tr.workspaceModeResources), findsOneWidget);
    expect(find.text(tr.workspaceModeSchedule), findsOneWidget);
    expect(find.text(tr.workspaceModeOnSet), findsOneWidget);
    expect(find.text(tr.workspaceModeBudget), findsOneWidget);
    expect(find.text(tr.workspaceModeProduction), findsOneWidget);
  });

  testWidgets('the active mode is tinted primary, the others onSurfaceVariant', (tester) async {
    await tester.pumpWidget(_wrapInApp(_switcher(activeMode: OcptWorkspaceMode.budget)));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
    final colorScheme = Theme.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)))
        .colorScheme;

    final activeText = tester.widget<Text>(find.text(tr.workspaceModeBudget));
    final inactiveText = tester.widget<Text>(find.text(tr.workspaceModeScreenplay));

    expect(activeText.style?.color, colorScheme.primary);
    expect(inactiveText.style?.color, colorScheme.onSurfaceVariant);
  });

  testWidgets('tapping an entry dispatches its mode through onModeSelected', (tester) async {
    OcptWorkspaceMode? selected;

    await tester.pumpWidget(_wrapInApp(_switcher(onModeSelected: (mode) => selected = mode)));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
    await tester.tap(find.text(tr.workspaceModeBudget));
    await tester.pumpAndSettle();

    expect(selected, OcptWorkspaceMode.budget);
  });

  group('wide band', () {
    for (final width in const [601.0, 768.0, 1200.0]) {
      testWidgets('shows every mode in the fixed order at ${width.toInt()} px', (tester) async {
        setWindow(tester, Size(width, 844));

        await tester.pumpWidget(
          _wrapInApp(_switcher(phoneModeOrder: ocptPhoneModeOrderOf([OcptWorkspaceMode.budget]))),
        );
        await tester.pumpAndSettle();

        expect(_entries, findsNWidgets(OcptWorkspaceMode.values.length));
        final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
        final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message);
        expect(tooltips, [
          for (final mode in OcptWorkspaceMode.values)
            if (mode.isImplemented)
              ocptWorkspaceModeLabel(tr, mode)
            else
              tr.workspaceModeComingSoonTooltip(ocptWorkspaceModeLabel(tr, mode)),
        ]);
        expect(find.byIcon(Icons.more_horiz), findsNothing);
      });
    }

    testWidgets('names every mode at 768 px', (tester) async {
      setWindow(tester, const Size(768, 844));

      await tester.pumpWidget(_wrapInApp(_switcher()));
      await tester.pumpAndSettle();

      expect(_labels(tester), hasLength(OcptWorkspaceMode.values.length));
    });
  });

  group('phone band', () {
    for (final (width, scale) in const [
      (320.0, 1.0),
      (360.0, 1.0),
      (390.0, 1.0),
      (320.0, 1.6),
      (390.0, 1.6),
    ]) {
      testWidgets('shows four modes and More at ${width.toInt()} px, text scaled $scale', (
        tester,
      ) async {
        setWindow(tester, Size(width, 844));

        await tester.pumpWidget(_wrapInApp(_switcher(), textScale: scale));
        // A RenderFlex overflow raises through the framework, which fails the test here.
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
        expect(_labels(tester), [
          tr.workspaceModeScreenplay,
          tr.workspaceModeSchedule,
          tr.workspaceModeOnSet,
          tr.workspaceModeProduction,
          tr.workspaceModeMore,
        ]);
        expect(_entries, findsNWidgets(5));
        // A label that shrinks does not move its icon out of line with the others.
        // The "coming soon" marker sits at the corner of an icon: it is not one of the icons.
        final icons = find.descendant(
          of: _entries,
          matching: find.byWidgetPredicate(
            (widget) => widget is Icon && widget.icon != Icons.schedule,
          ),
        );
        expect({
          for (var index = 0; index < 5; index++) tester.getTopLeft(icons.at(index)).dy,
        }, hasLength(1));
        for (var index = 0; index < 5; index++) {
          final size = tester.getSize(_entries.at(index));
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.width, closeTo(width / 5, 0.01));
        }
      });
    }

    testWidgets('follows the chosen order', (tester) async {
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(_switcher(phoneModeOrder: ocptPhoneModeOrderOf([OcptWorkspaceMode.budget]))),
      );
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      expect(_labels(tester).first, tr.workspaceModeBudget);
    });

    testWidgets('gives More the name of a hidden active mode, and still opens the sheet', (
      tester,
    ) async {
      final router = await registerPoppingRouter();
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(_switcher(activeMode: OcptWorkspaceMode.budget), router: router),
      );
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      expect(_labels(tester).last, tr.workspaceModeBudget);
      expect(find.text(tr.workspaceModeMore), findsNothing);
      final label = tester.widget<Text>(find.text(tr.workspaceModeBudget));
      final colors = Theme.of(tester.element(find.byType(OcptWorkspaceModeSwitcher))).colorScheme;
      expect(label.style?.color, colors.primary);

      await tester.tap(_entries.last);
      await tester.pumpAndSettle();

      expect(find.byType(OcptWorkspaceMoreModesSheet), findsOneWidget);
    });

    testWidgets('says that a hidden active mode opens the others, whose conflicts it counts', (
      tester,
    ) async {
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(
          _switcher(
            activeMode: OcptWorkspaceMode.budget,
            openConflictCounts: const {OcptWorkspaceMode.resources: 2},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message);
      expect(
        tooltips.last,
        '${tr.workspaceModeBudget} · ${tr.workspaceModeOtherModesTitle} · '
        '${tr.conflictsModeDotTooltip(2)}',
      );
    });

    testWidgets('is still the bar of a phone at 600 px', (tester) async {
      setWindow(tester, const Size(600, 844));

      await tester.pumpWidget(_wrapInApp(_switcher()));
      await tester.pumpAndSettle();

      expect(_entries, findsNWidgets(5));
    });

    testWidgets('puts the conflicts of the hidden modes on More', (tester) async {
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(
          _switcher(
            openConflictCounts: const {OcptWorkspaceMode.resources: 2, OcptWorkspaceMode.budget: 1},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message);
      expect(tooltips.last, '${tr.workspaceModeMore} · ${tr.conflictsModeDotTooltip(3)}');
      expect(
        find.descendant(of: _entries.last, matching: find.byWidgetPredicate(_isConflictDot)),
        findsOneWidget,
      );
      expect(find.byWidgetPredicate(_isConflictDot), findsOneWidget);
    });

    testWidgets('a mode picked from the sheet is selected once, and closes it', (tester) async {
      final router = await registerPoppingRouter();
      final selected = <OcptWorkspaceMode>[];
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(_wrapInApp(_switcher(onModeSelected: selected.add), router: router));
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      await tester.tap(find.text(tr.workspaceModeMore));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.workspaceModeResources));
      await tester.pumpAndSettle();

      expect(selected, [OcptWorkspaceMode.resources]);
      expect(find.byType(OcptWorkspaceMoreModesSheet), findsNothing);
    });

    testWidgets('closing the sheet without a choice asks for nothing', (tester) async {
      final router = await registerPoppingRouter();
      final selected = <OcptWorkspaceMode>[];
      var orderRequests = 0;
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(
          _switcher(onModeSelected: selected.add, onPhoneModeOrderRequested: () => orderRequests++),
          router: router,
        ),
      );
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      await tester.tap(find.text(tr.workspaceModeMore));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(OcptWorkspaceMoreModesSheet), findsNothing);
      expect(selected, isEmpty);
      expect(orderRequests, 0);
    });

    testWidgets('asking for the order closes the sheet and is reported', (tester) async {
      final router = await registerPoppingRouter();
      var orderRequests = 0;
      setWindow(tester, const Size(390, 844));

      await tester.pumpWidget(
        _wrapInApp(_switcher(onPhoneModeOrderRequested: () => orderRequests++), router: router),
      );
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
      await tester.tap(find.text(tr.workspaceModeMore));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.workspaceModeChooseOrderAction));
      await tester.pumpAndSettle();

      expect(orderRequests, 1);
      expect(find.byType(OcptWorkspaceMoreModesSheet), findsNothing);
    });
  });
}

/// Tell whether [widget] is the dot telling a mode has open conflicts.
bool _isConflictDot(Widget widget) =>
    widget is Container &&
    widget.decoration is BoxDecoration &&
    (widget.decoration! as BoxDecoration).shape == BoxShape.circle &&
    widget.constraints?.maxWidth == 8;
