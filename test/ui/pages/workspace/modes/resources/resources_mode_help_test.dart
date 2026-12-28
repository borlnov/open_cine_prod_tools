// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_tab_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'resources_mode_scenarios_test_doubles.dart';

/// The size of a window below the compact breakpoint that is no phone.
const _compact = Size(700, 900);

/// A phone.
const _phone = Size(360, 640);

/// Run the tests of the help of the resources mode: when it opens, and that what its pages say is
/// what the mounted mode does.
void main() {
  final harness = ResourcesScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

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

  /// Press the toolbar button that shows or hides the left panel.
  Future<void> toggleLeftPanel(WidgetTester tester) =>
      harness.tap(tester, find.byTooltip(harness.trOf(tester).workspaceToggleLeftDockTooltip));

  group('the help opens by itself', () {
    testWidgets('once, the first time, and not again at the next opening', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
      final tr = harness.trOf(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.resourcesHelpListsTitle), findsOneWidget);

      await harness.tap(tester, find.text(tr.modeHelpSkipAction));
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.resources});

      await harness.mount(tester);
      await waitForNothing(tester);
      expect(dialog, findsNothing);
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

    testWidgets('not when the mode was reached by a request to reveal a record, even once the '
        'workspace has cleared it', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final personId = await harness.seedPerson('Alice');
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        harness.wrap(
          OcptResourcesMode(
            revealRequest: OcptResourcesRevealRequest(
              tab: OcptResourcesTab.people,
              recordId: personId,
            ),
          ),
        ),
      );
      // The workspace takes the request back as soon as the mode has taken it, and builds the mode
      // again without it, which is what the mode sees by the time its loading ends.
      await tester.pumpWidget(harness.wrap(const OcptResourcesMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.text('Alice')));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('not when the mode was reached from a conflict, even once the workspace has '
        'cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final personId = await harness.seedPerson('Alice');
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        harness.wrap(
          OcptResourcesMode(
            objectRevealRequest: OcptObjectRevealRequest(
              request: OcptConflictGoToRequest(
                tableName: 'people',
                rowId: personId,
                conflictId: 'c1',
                mode: OcptWorkspaceMode.resources,
                steps: [OcptPlaceStep(tableName: 'people', rowId: personId)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(harness.wrap(const OcptResourcesMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.text('Alice')));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('an empty address book does not prevent it', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      expect(await harness.readPeople(), isEmpty);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

      expect(dialog, findsOneWidget);
    });

    testWidgets('and the entry of the menu, the first one, opens it again', (tester) async {
      await harness.mount(tester);
      expect(dialog, findsNothing);

      await harness.tap(tester, find.byIcon(Icons.more_vert));
      final tr = harness.trOf(tester);
      final entries = tester.widgetList<PopupMenuItem<void>>(find.byType(PopupMenuItem<void>));
      expect((entries.first.child! as Text).data, tr.modeHelpMenuEntry);

      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(dialog, findsOneWidget);
    });
  });

  group('page 1: the four lists', () {
    testWidgets('the four tabs of the left panel each hold a list with its add button', (
      tester,
    ) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      for (final (tab, add) in [
        (tr.resourcesTabPeople, tr.resourcesAddPersonAction),
        (tr.resourcesTabRoles, tr.resourcesAddRoleAction),
        (tr.resourcesTabLocations, tr.resourcesAddLocationAction),
        (tr.resourcesTabElements, tr.resourcesAddElementAction),
      ]) {
        await harness.openTab(tester, tab);
        expect(find.text(add), findsOneWidget, reason: tab);
      }
    });

    testWidgets('a tablet window shows them only once the left panel is open', (tester) async {
      await harness.mount(tester, size: _compact);
      final tr = harness.trOf(tester);
      expect(ocptIsCompactWidth(_compact.width), isTrue);
      expect(find.byType(OcptResourcesTabBar), findsNothing);
      expect(find.text(tr.resourcesAddPersonAction), findsNothing);

      await toggleLeftPanel(tester);

      expect(find.byType(OcptResourcesTabBar), findsOneWidget);
      expect(find.text(tr.resourcesAddPersonAction), findsOneWidget);
    });

    testWidgets('a phone opens on them', (tester) async {
      await harness.mount(tester, size: _phone);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptResourcesTabBar), findsOneWidget);
      expect(find.text(tr.resourcesAddPersonAction), findsOneWidget);
    });
  });

  group('page 2: the roles come from the screenplay', () {
    testWidgets('a character of the screenplay is a role, whose name is not typed', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      expect(await harness.readRoles(), isNotEmpty);

      await harness.openTab(tester, tr.resourcesTabRoles);
      await harness.tap(tester, find.text('SAM'));

      expect(find.text(tr.resourcesRoleNameFromScreenplayNote), findsOneWidget);
      expect(harness.fieldHinted(tr.resourcesRoleNameHint), findsNothing);
    });
  });

  group('page 3: choosing an actor', () {
    testWidgets('a candidate retained from its menu becomes the cast of the role', (tester) async {
      final roleId = await harness.seedRole('Ghost');
      final aliceId = await harness.seedPerson('Alice', lastName: 'Smith');
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.openTab(tester, tr.resourcesTabRoles);
      await harness.tap(tester, find.text('Ghost'));
      expect(find.text(tr.resourcesRoleCandidatesCardTitle), findsOneWidget);
      await harness.tap(tester, find.text(tr.resourcesAddCandidateToRoleAction));
      await harness.tap(tester, find.text('Alice Smith').last);
      await harness.tap(tester, find.byTooltip(tr.resourcesRoleCandidateActionsTooltip));
      await harness.tap(tester, find.text(tr.resourcesRoleCandidateStatusRetained));

      final candidates = (await harness.readCandidates())[roleId]!;
      expect(candidates.single.status, OcptRoleCandidateStatus.retained);
      expect(
        (await harness.readRoles()).singleWhere((role) => role.id == roleId).personId,
        aliceId,
      );
    });
  });

  group('page 3: the card offers a person only once the address book holds one', () {
    testWidgets('a role of a new project has no one to add, and the drawing shows the control', (
      tester,
    ) async {
      await harness.seedRole('Ghost');
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.openTab(tester, tr.resourcesTabRoles);
      await harness.tap(tester, find.text('Ghost'));
      expect(find.text(tr.resourcesRoleCandidatesCardTitle), findsOneWidget);
      expect(find.text(tr.resourcesAddCandidateToRoleAction), findsNothing);

      final pages = ocptResourcesHelpPagesOf(tester.element(find.byType(OcptResourcesMode)));
      expect(
        pages[2].body,
        tr.resourcesHelpCastBody(
          tr.resourcesTabPeople,
          tr.resourcesRoleCandidatesCardTitle,
          tr.resourcesRoleCandidateStatusRetained,
        ),
      );
    });

    testWidgets('the drawing of the page shows the control that adds a candidate', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byIcon(Icons.more_vert));
      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      for (var turn = 0; turn < 2; turn++) {
        await harness.tap(tester, find.text(tr.modeHelpNextAction));
      }

      expect(
        find.descendant(of: dialog, matching: find.text(tr.resourcesAddCandidateToRoleAction)),
        findsOneWidget,
      );
    });
  });

  group('the pages follow a window resized with the help open', () {
    testWidgets('a wide window narrowed has the compact words for the lists', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byIcon(Icons.more_vert));
      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(find.text(tr.resourcesHelpListsCompactBody), findsNothing);

      tester.view.physicalSize = _compact;
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(tr.resourcesHelpListsCompactBody), findsOneWidget);
    });
  });

  group('page 4: the unavailabilities', () {
    testWidgets('the button of the person sheet records a day they cannot work', (tester) async {
      final aliceId = await harness.seedPerson('Alice', lastName: 'Smith');
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text('Alice Smith'));
      expect(find.text(tr.resourcesUnavailabilitiesTitle), findsOneWidget);

      await harness.tapScrolled(tester, find.text(tr.resourcesAddUnavailabilityAction));
      await harness.tap(tester, find.text('OK'));

      final person = (await harness.readPeople()).singleWhere((person) => person.id == aliceId);
      expect(person.unavailabilities, hasLength(1));
    });
  });

  group('page 6: photos and documents', () {
    testWidgets('it names the buttons of a document and draws them', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byIcon(Icons.more_vert));
      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      for (var turn = 0; turn < 5; turn++) {
        await harness.tap(tester, find.text(tr.modeHelpNextAction));
      }

      expect(find.text(tr.resourcesHelpFilesTitle), findsOneWidget);
      expect(
        find.text(
          tr.resourcesHelpFilesBody(tr.documentFileDownloadAction, tr.documentFileOpenAction),
        ),
        findsOneWidget,
      );
      for (final label in [tr.documentFileDownloadAction, tr.documentFileOpenAction]) {
        expect(find.descendant(of: dialog, matching: find.text(label)), findsOneWidget);
      }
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
                    pagesBuilder: ocptResourcesHelpPagesOf,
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

          for (var page = 0; page < 6; page++) {
            expect(tester.takeException(), isNull);
            final button = find.text(page < 5 ? tr.modeHelpNextAction : tr.modeHelpDoneAction);
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            if (page < 5) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
