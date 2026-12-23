// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_cards_summary.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_age.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_dashed_border.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// Matches the words that name a card or an offload, which nothing may say while the crew does not
/// track its cards.
final _cardWords = RegExp('card|offload', caseSensitive: false);

/// Run the scenarios of the optional card tracking in the on-set mode, which drive it from outside
/// through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Read the devices, the reels and the cards back from the database.
  Future<OcptOnSetMedia> readMedia() =>
      harness.projectsManager.onSetMediaService.loadMedia(database: harness.database).valueOrFail;

  /// Seed a day holding a shot being shot with one take, store [role] and, when [tracks], turn the
  /// card tracking on. Declare [cardCount] cards, the first sitting on the reel of the take.
  /// Returns the id of the take and the one of its day.
  Future<({String takeId, String dayId})> open(
    WidgetTester tester, {
    OcptOnSetRole role = OcptOnSetRole.cinematographer,
    bool tracks = true,
    int cardCount = 0,
    int shotCount = 2,
    bool mount = true,
  }) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(shotCount);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));

    final cards = harness.projectsManager.onSetMediaCardsService;
    if (tracks) {
      await cards.setTracksMediaOffload(database: harness.database, tracks: true).okOrFail;
    }
    for (var index = 1; index <= cardCount; index++) {
      await cards
          .createCard(
            database: harness.database,
            kind: OcptRecordingDeviceKind.camera,
            label: 'Card $index',
          )
          .okOrFail;
    }
    if (cardCount > 0) {
      final media = await readMedia();
      await cards
          .putCardInDevice(
            database: harness.database,
            takeId: takeId,
            deviceId: media.devices.first.id,
            cardId: media.cards.first.id,
            reelLabel: 'A001',
          )
          .okOrFail;
    }
    if (mount) {
      await harness.mount(tester);
    }

    return (takeId: takeId, dayId: dayId);
  }

  /// Move the first card out of the camera with the second one, between two takes, so that the
  /// reel of the first is left to be offloaded.
  Future<void> leaveFirstCardToOffload() async {
    final media = await readMedia();
    await harness.projectsManager.onSetMediaCardsService
        .putCardInDevice(
          database: harness.database,
          takeId: null,
          deviceId: media.devices.first.id,
          cardId: media.cards[1].id,
          reelLabel: 'A002',
        )
        .okOrFail;
  }

  /// Get the text of every [Text] on screen.
  List<String> screenTexts(WidgetTester tester) => [
    for (final widget in tester.widgetList<Text>(find.byType(Text)))
      widget.data ?? widget.textSpan?.toPlainText() ?? '',
  ];

  /// Open the day sheet through the toolbar chip, scrolled to its last row.
  Future<Tr> openDaySheet(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();

    return tr;
  }

  group('the option', () {
    testWidgets('is offered where the cards row stands, by a dashed row, to the roles with cards', (
      tester,
    ) async {
      await open(tester, tracks: false);
      final tr = harness.trOf(tester);
      final row = find.widgetWithText(OutlinedButton, tr.onSetCardsOptionOff);

      expect(row, findsOneWidget);
      expect(find.byType(OcptOnSetDashedBorder), findsWidgets);
      await harness.tap(tester, row);

      expect(find.text(tr.onSetCardsOptionTitle), findsOneWidget);
    });

    testWidgets('comes under the roles in the day sheet of a role that notes its cards', (
      tester,
    ) async {
      await open(tester, tracks: false);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));

      final option = tester.getTopLeft(
        find.descendant(
          of: find.byType(OcptOnSetDaySheet),
          matching: find.text(tr.onSetCardsOptionOff),
        ),
      );
      final lastRole = tester.getTopLeft(
        find.text(ocptOnSetRoleLabel(tr, OcptOnSetRole.values.last)),
      );
      expect(option.dy, greaterThan(lastRole.dy));
      // And it comes above the text size, which a scroll brings in sight.
      await tester.scrollUntilVisible(
        find.text(tr.onSetSheetTextSizeTitle),
        100,
        scrollable: find
            .descendant(of: find.byType(OcptOnSetSheetFrame), matching: find.byType(Scrollable))
            .first,
      );
      final optionAfter = tester.getTopLeft(
        find.descendant(
          of: find.byType(OcptOnSetDaySheet),
          matching: find.text(tr.onSetCardsOptionOff),
        ),
      );
      final textSize = tester.getTopLeft(find.text(tr.onSetSheetTextSizeTitle));
      expect(optionAfter.dy, lessThan(textSize.dy));
    });

    testWidgets('ends the day sheet, opens its own sheet, and is written for the crew', (
      tester,
    ) async {
      await open(tester, tracks: false);
      final tr = await openDaySheet(tester);

      final inSheet = find.descendant(
        of: find.byType(OcptOnSetDaySheet),
        matching: find.text(tr.onSetCardsOptionOff),
      );
      expect(inSheet, findsOneWidget);
      await harness.tap(tester, inSheet);

      expect(find.text(tr.onSetCardsOptionTitle), findsOneWidget);
      expect(find.text(tr.onSetCardsOptionHint), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await harness.pumpUntil(tester, () => tester.widget<Switch>(find.byType(Switch)).value);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      expect((await tester.runAsync(readMedia))!.tracksMediaOffload, isTrue);

      // Back to the day sheet, whose row now reads the option on.
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      await tester.scrollUntilVisible(
        find.text(tr.onSetCardsOptionOn),
        100,
        scrollable: find
            .descendant(of: find.byType(OcptOnSetSheetFrame), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text(tr.onSetCardsOptionOn), findsOneWidget);
    });

    for (final role in OcptOnSetRole.values) {
      testWidgets('off, nothing names a card or an offload in the body of $role', (tester) async {
        await open(tester, role: role, tracks: false);

        // The two roles that note their cards offer the option, in a dashed row.
        final tr = harness.trOf(tester);
        final offersOption = role == OcptOnSetRole.cinematographer || role == OcptOnSetRole.sound;
        expect(
          screenTexts(tester).where(_cardWords.hasMatch),
          offersOption ? [tr.onSetCardsOptionOff] : isEmpty,
        );
      });
    }

    testWidgets('off, nothing names a card in the sheets but the one option row', (tester) async {
      await open(tester, role: OcptOnSetRole.scriptSupervisor, tracks: false);
      final tr = await openDaySheet(tester);

      final names = screenTexts(tester).where(_cardWords.hasMatch).toList();
      expect(names, [tr.onSetCardsOptionOff]);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      // The devices sheet and the menu of a device.
      await harness.tap(tester, find.byType(OcptOnSetDevicesLine));
      expect(find.text(tr.onSetDevicesTitle(1)), findsOneWidget);
      expect(screenTexts(tester).where(_cardWords.hasMatch), isEmpty);
      await harness.tap(tester, find.byTooltip(tr.onSetDeviceMenuTooltip).first);
      expect(find.text(tr.onSetDeviceMenuNewReel), findsOneWidget);
      expect(screenTexts(tester).where(_cardWords.hasMatch), isEmpty);
    });
  });

  group('the cards row', () {
    testWidgets('names the card and the reel of the camera on the equipment line', (tester) async {
      await open(tester, cardCount: 2);

      // Drawn or not, the card and the reel are named by the line.
      final line = find.descendant(
        of: find.byType(OcptOnSetDeviceStrip),
        matching: find.byWidgetPredicate(
          (widget) => widget is Tooltip && (widget.message ?? '').startsWith('Card 1, A001'),
        ),
      );
      expect(line, findsOneWidget);
    });

    testWidgets('has a red triangle for a card to offload', (tester) async {
      await open(tester, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      final row = find.widgetWithText(OutlinedButton, tr.onSetCardsRowToOffload(1));
      final icon = tester.widget<Icon>(
        find.descendant(of: row, matching: find.byIcon(Icons.warning_amber_rounded)),
      );
      expect(icon.color, Theme.of(tester.element(row)).colorScheme.error);
    });

    testWidgets('has an amber triangle for a card on a single copy, and no green', (tester) async {
      await open(tester, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      final media = await readMedia();
      await harness.projectsManager.onSetMediaCardsService
          .markReelOffloaded(
            database: harness.database,
            reelId: media.loads.firstWhere((load) => load.label == 'A001').id,
            offloadedBy: '',
          )
          .okOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      final row = find.widgetWithText(OutlinedButton, tr.onSetCardsRowSingleCopy(1));
      final icon = tester.widget<Icon>(
        find.descendant(of: row, matching: find.byIcon(Icons.warning_amber_rounded)),
      );
      expect(icon.color, ocptWarningColor(tester.element(row)));
    });

    testWidgets('has no triangle when nothing is to offload', (tester) async {
      await open(tester, cardCount: 2);
      final tr = harness.trOf(tester);

      final row = find.widgetWithText(OutlinedButton, tr.onSetCardsRowQuiet);
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byIcon(Icons.warning_amber_rounded)),
        findsNothing,
      );
    });

    test('says each state in its own words', () async {
      final tr = await Tr.delegate.load(const Locale('en', 'GB'));
      String say(OcptMediaCardsSummaryLevel level, int count, [OcptMediaCardAge? age]) =>
          ocptOnSetCardsSummaryTextOf(
            tr,
            OcptMediaCardsSummary(level: level, count: count, age: age),
          );

      expect(say(OcptMediaCardsSummaryLevel.none, 0), 'Cards · none declared');
      expect(say(OcptMediaCardsSummaryLevel.quiet, 0), 'Cards · nothing to offload');
      expect(say(OcptMediaCardsSummaryLevel.toOffload, 2), '2 cards to offload');
      expect(
        say(OcptMediaCardsSummaryLevel.toOffload, 1, OcptMediaCardAge.yesterday),
        '1 card from yesterday to offload',
      );
      expect(
        say(OcptMediaCardsSummaryLevel.toOffload, 3, OcptMediaCardAge.earlier),
        '3 cards to offload, some from a past day',
      );
      expect(say(OcptMediaCardsSummaryLevel.singleCopy, 1), '1 card with a single copy');
    });
  });

  group('the cards', () {
    testWidgets('are reached from the row ending the body of a role, counting its own kind', (
      tester,
    ) async {
      await open(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetCardsRowNone), findsOneWidget);
    });

    testWidgets('say where each one stands, and the record notes an offload', (tester) async {
      await open(tester, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetCardsRowToOffload(1)), findsOneWidget);
      await harness.tap(tester, find.text(tr.onSetCardsRowToOffload(1)));

      expect(find.text(tr.onSetCardsTitle), findsOneWidget);
      expect(find.text(tr.onSetCardsSegmentPicture), findsOneWidget);
      expect(find.text('Card 1'), findsOneWidget);
      expect(
        find.text(
          tr.onSetCardsStateLine(tr.onSetCardsReasonToOffload, tr.onSetCardsReelWord('A001')),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          tr.onSetCardsStateLine(tr.onSetCardsReasonInCamera('A'), tr.onSetCardsReelWord('A002')),
        ),
        findsOneWidget,
      );
      // One in the list, and one in the row of the body under it.
      expect(find.byIcon(Icons.warning_amber_rounded), findsNWidgets(2));

      await harness.tap(tester, find.text('Card 1'));
      expect(find.text(tr.onSetCardsActionOffloaded), findsOneWidget);
      await tester.tap(find.text(tr.onSetCardsActionOffloaded));
      await harness.pumpUntil(tester, () => find.text(tr.onSetCardsUndoLast).evaluate().isNotEmpty);

      final reels = (await tester.runAsync(readMedia))!.loads;
      final reel = reels.firstWhere((OcptMediaLoad load) => load.label == 'A001');
      expect(reel.offloadedAt, isNotNull);
      expect(reel.backupCount, 1);
      // This device was given no name, so nobody is named for the offload.
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(find.text(tr.onSetCardsActionAddCopy), findsOneWidget);
    });

    testWidgets('are added under a name no other card carries', (tester) async {
      await open(tester, cardCount: 2);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetCardsRowQuiet));

      await harness.tap(tester, find.text(tr.onSetCardsAdd));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Card 3');

      await tester.enterText(find.byType(TextField), ' card 1 ');
      await tester.pumpAndSettle();
      expect(find.text(tr.onSetCardsNameTaken), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, tr.onSetCardsAddAction))
            .onPressed,
        isNull,
      );

      await tester.enterText(find.byType(TextField), 'Card 3');
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.onSetCardsAddAction));
      await harness.pumpUntil(tester, () => find.text('Card 3').evaluate().isNotEmpty);

      expect(
        (await tester.runAsync(readMedia))!.cards.map((card) => card.label),
        contains('Card 3'),
      );
    });

    testWidgets('are deleted only when they never held a reel, after a confirmation', (
      tester,
    ) async {
      await open(tester, cardCount: 2);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetCardsRowQuiet));

      // Card 1 holds the reel of the take: no deletion offered.
      await harness.tap(tester, find.text('Card 1'));
      expect(find.text(tr.onSetCardsDelete), findsNothing);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.text('Card 2'));
      await harness.tap(tester, find.text(tr.onSetCardsDelete));
      expect(find.text(tr.onSetCardsDeleteTitle('Card 2')), findsOneWidget);
      await tester.tap(find.text(tr.onSetCardsDelete).last);
      await harness.pumpUntil(tester, () => find.text('Card 2').evaluate().isEmpty);

      expect((await tester.runAsync(readMedia))!.cards.map((card) => card.label), ['Card 1']);
    });
  });

  group('the change of card', () {
    testWidgets('from the devices sheet, puts another card in the device and says what left', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.scriptSupervisor, cardCount: 2);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byType(OcptOnSetDevicesLine));

      // The device says which card it holds, and offers the change instead of a new reel.
      expect(find.text('Card 1 · ${tr.onSetReelName('A001')}'), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetDeviceMenuTooltip).first);
      expect(find.text(tr.onSetDeviceMenuNewReel), findsNothing);
      await harness.tap(tester, find.text(tr.onSetCardsMenuChange));

      expect(find.text(tr.onSetCardsChangeTitle(tr.onSetCameraName('A'))), findsOneWidget);
      expect(find.text(tr.onSetCardsChangeQuestionCamera('A')), findsOneWidget);
      await harness.tap(
        tester,
        find.text(tr.onSetCardsChoiceLine('Card 2', tr.onSetCardsReasonNeverUsed)),
      );
      await tester.tap(find.text(tr.onSetCardsChanged));
      await harness.pumpUntil(
        tester,
        () => find
            .text(tr.onSetCardsDeparture('Card 1', tr.onSetCardsReelWord('A001')))
            .evaluate()
            .isNotEmpty,
      );

      final media = (await tester.runAsync(readMedia))!;
      final onDevice = media.loads.where((load) => load.cardId == media.cards[1].id);
      expect(onDevice, hasLength(1));
      expect(find.text('Card 2 · ${tr.onSetReelName(onDevice.single.label)}'), findsOneWidget);
    });

    testWidgets('asks before a card whose reel is to offload goes back, then formatted or not', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.scriptSupervisor, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byType(OcptOnSetDevicesLine));
      await harness.tap(tester, find.byTooltip(tr.onSetDeviceMenuTooltip).first);
      await harness.tap(tester, find.text(tr.onSetCardsMenuChange));

      await harness.tap(tester, find.text(tr.onSetCardsOthers(2)));
      await harness.tap(tester, find.textContaining('Card 1'));
      expect(
        find.text(tr.onSetCardsConfirmToOffload('Card 1', tr.onSetCardsReelWord('A001'))),
        findsOneWidget,
      );
      await harness.tap(tester, find.text(tr.onSetCardsConfirmAction));

      expect(find.text(tr.onSetCardsFormatted), findsOneWidget);
      expect(find.text(tr.onSetCardsNotFormatted(tr.onSetCardsReelWord('A001'))), findsOneWidget);
    });
  });

  group('one card still in its device at the end of the day', () {
    /// Seed one shot with a camera card and a recorder card each in its device, then validate
    /// the last shot of the day.
    Future<void> seedEndOfDay(WidgetTester tester, OcptOnSetRole role) async {
      await open(tester, role: role, cardCount: 1, shotCount: 1, mount: false);
      final cards = harness.projectsManager.onSetMediaCardsService;
      await harness.projectsManager.onSetMediaService
          .createRecorder(
            database: harness.database,
            takeId: (await harness.readTakes()).single.id,
            label: 'Son',
            slateCode: 'S',
          )
          .okOrFail;
      await cards
          .createCard(
            database: harness.database,
            kind: OcptRecordingDeviceKind.soundRecorder,
            label: 'Card S1',
          )
          .okOrFail;
      final media = await readMedia();
      await cards
          .putCardInDevice(
            database: harness.database,
            takeId: (await harness.readTakes()).single.id,
            deviceId: media.devices
                .firstWhere((device) => device.kind == OcptRecordingDeviceKind.soundRecorder)
                .id,
            cardId: media.cards.firstWhere((card) => card.label == 'Card S1').id,
            reelLabel: '261208',
          )
          .okOrFail;
      await harness.mount(tester);
    }

    testWidgets('names the card of the recorder on the line of the sound body', (tester) async {
      await seedEndOfDay(tester, OcptOnSetRole.sound);

      final line = find.descendant(
        of: find.byType(OcptOnSetDeviceStrip),
        matching: find.byWidgetPredicate(
          (widget) => widget is Tooltip && (widget.message ?? '').startsWith('Card S1'),
        ),
      );
      expect(line, findsOneWidget);
    });

    testWidgets('is the same story for the alert, the picture row and the sound row', (
      tester,
    ) async {
      await seedEndOfDay(tester, OcptOnSetRole.scriptSupervisor);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetValidateShot));
      await harness.pumpUntil(
        tester,
        () => find.text(tr.onSetCardsAlertEndOfDay(2)).evaluate().isNotEmpty,
      );
      expect(find.text(tr.onSetCardsAlertEndOfDay(2)), findsOneWidget);

      // The same cards, the same day, read by the other trades: both rows count what the alert
      // does.
      for (final (role, kind) in [
        (OcptOnSetRole.cinematographer, 'Card 1'),
        (OcptOnSetRole.sound, 'Card S1'),
      ]) {
        await harness.propertiesManager.onSetRole.store(role);
        await tester.pumpWidget(const SizedBox());
        await harness.mount(tester);
        final row = find.widgetWithText(OutlinedButton, tr.onSetCardsRowToOffload(1));
        expect(row, findsOneWidget, reason: 'the row of $role counts the card of $kind');
        final icon = tester.widget<Icon>(
          find.descendant(of: row, matching: find.byIcon(Icons.warning_amber_rounded)),
        );
        expect(icon.color, Theme.of(tester.element(row)).colorScheme.error);

        await tester.ensureVisible(row);
        await harness.tap(tester, row);
        expect(find.text(kind), findsOneWidget);
        final listRow = find.ancestor(of: find.text(kind), matching: find.byType(OcptOnSetListRow));
        expect(
          find.descendant(of: listRow, matching: find.textContaining(tr.onSetCardsReasonToOffload)),
          findsOneWidget,
          reason: 'the card in its device says it is to be offloaded',
        );
        expect(
          find.descendant(of: listRow, matching: find.byIcon(Icons.warning_amber_rounded)),
          findsOneWidget,
        );
      }

      await harness.propertiesManager.onSetRole.store(OcptOnSetRole.production);
      await tester.pumpWidget(const SizedBox());
      await harness.mount(tester);
      expect(find.text(tr.onSetCardsProductionRow(2)), findsOneWidget);
    });
  });

  group('under a read-only preview', () {
    testWidgets('has no dashed row to turn the card tracking on, which would write', (
      tester,
    ) async {
      await open(tester, cardCount: 2, mount: false, tracks: false);
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      await tester.runAsync(() => harness.projectsManager.previewVersion(version!.id));
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      // A preview has no current shot: it looks at one through the list of the shots.
      await harness.tap(tester, find.text(tr.onSetPickAnotherShot));
      await harness.tap(tester, find.text('08:00'));

      expect(find.text(tr.onSetNoCurrentShot), findsNothing);
      expect(find.text(tr.onSetCardsOptionOff), findsNothing);
      expect(find.byType(OcptOnSetDeviceStrip), findsOneWidget);
    });
  });

  group('the alert', () {
    testWidgets(
      'is amber once the last shot of the day is validated, and opens the list read only',
      (tester) async {
        await open(
          tester,
          role: OcptOnSetRole.scriptSupervisor,
          cardCount: 2,
          shotCount: 1,
          mount: false,
        );
        await leaveFirstCardToOffload();
        await harness.mount(tester);
        final tr = harness.trOf(tester);

        // The last shot of the day is not validated yet: nothing to say.
        expect(find.text(tr.onSetCardsAlertEndOfDay(1)), findsNothing);

        await harness.tap(tester, find.text(tr.onSetValidateShot));
        await harness.pumpUntil(
          tester,
          () => find.text(tr.onSetCardsAlertEndOfDay(1)).evaluate().isNotEmpty,
        );
        expect(find.text(tr.onSetCardsAlertEndOfDay(1)), findsOneWidget);

        await harness.tap(tester, find.text(tr.onSetCardsAlertEndOfDay(1)));
        expect(find.text('Card 1'), findsOneWidget);
        expect(find.text(tr.onSetCardsAdd), findsNothing);
        await harness.tap(tester, find.text('Card 1'));
        expect(find.text(tr.onSetCardsActionOffloaded), findsNothing);
      },
    );

    testWidgets('is red for a card of the day before, whose reel is still not offloaded', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.director, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      final laterDay = await harness.seedDay(DateTime(2099, 3, 2));
      final lateShots = await harness.seedShots(1);
      final slotId =
          (await harness.projectsManager.scheduleService
                  .loadSchedule(database: harness.database)
                  .valueOrFail)
              .slotsByDayId[laterDay]!
              .first
              .id;
      await harness.projectsManager.scheduleService
          .placeShot(database: harness.database, slotId: slotId, shotId: lateShots.first)
          .maybeValueOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      // On the day of the reel itself, nothing is said before the last shot is validated.
      expect(find.text(tr.onSetCardsAlertYesterday(1)), findsNothing);

      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      await harness.tap(tester, find.textContaining('D2'));

      expect(find.text(tr.onSetCardsAlertYesterday(1)), findsOneWidget);
    });

    testWidgets('is absent from the body of the production, which has its own row', (tester) async {
      await open(tester, role: OcptOnSetRole.production, cardCount: 2, mount: false);
      await leaveFirstCardToOffload();
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetCardsProductionRow(1)), findsOneWidget);
      await harness.tap(tester, find.text(tr.onSetCardsProductionRow(1)));

      // The list reads only: no card opens and none is added.
      expect(find.text('Card 1'), findsOneWidget);
      expect(find.text(tr.onSetCardsAdd), findsNothing);
      await harness.tap(tester, find.text('Card 1'));
      expect(find.text(tr.onSetCardsActionOffloaded), findsNothing);
    });
  });
}
