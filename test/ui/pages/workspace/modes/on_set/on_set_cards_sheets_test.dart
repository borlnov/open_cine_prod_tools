// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_change_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_name_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_record_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_tracking_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// Mount [child] on a phone-sized surface.
Future<void> _mount(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// Build the state of a card called [label] in the state [status], on a reel of the camera A.
OcptMediaCardState _state(
  String label,
  OcptMediaCardStatus status, {
  OcptMediaLoad? reel,
  OcptRecordingDeviceKind kind = OcptRecordingDeviceKind.camera,
  OcptRecordingDevice? device,
}) => OcptMediaCardState(
  card: OcptMediaCard(id: label, kind: kind, label: label, sortKey: label),
  status: status,
  reel: reel,
  device: device,
);

/// The camera A the cards sit in.
const _cameraA = OcptRecordingDevice(
  id: 'cam-a',
  kind: OcptRecordingDeviceKind.camera,
  label: 'A',
  numbering: OcptFileNumbering.sequential,
  sortKey: 'a',
);

/// Build a reel called [label], offloaded when [copies] is not zero.
OcptMediaLoad _reel(String label, {int copies = 0}) => OcptMediaLoad(
  id: label,
  deviceId: 'cam-a',
  label: label,
  mountedAt: DateTime.utc(2099, 3),
  cardId: 'card',
  offloadedAt: copies == 0 ? null : DateTime.utc(2099, 3, 1, 20),
  backupCount: copies,
);

/// Build a record sheet over [state], every callback withheld unless the test gives it.
OcptOnSetCardRecordSheet _record(
  OcptMediaCardState state, {
  List<OcptMediaLoad> reels = const [],
  int deviceCount = 1,
  bool isAlerting = false,
  VoidCallback? onOffloaded,
  VoidCallback? onCopyAdded,
  VoidCallback? onPutInDevice,
  VoidCallback? onChangeRequested,
  VoidCallback? onDeleteRequested,
  VoidCallback? onRenameRequested,
  VoidCallback? onUndoRequested,
  ValueChanged<String>? onOffloadedByChanged,
}) => OcptOnSetCardRecordSheet(
  state: state,
  reels: reels,
  lineCountByReelId: {for (final reel in reels) reel.id: 8},
  dayLabelOf: (reel) => 'D1',
  currentDate: null,
  dayDates: const {},
  isAlerting: isAlerting,
  offloadedBy: 'Ana',
  deviceCount: deviceCount,
  onOffloaded: onOffloaded,
  onCopyAdded: onCopyAdded,
  onPutInDevice: onPutInDevice,
  onChangeRequested: onChangeRequested,
  onOffloadedByChanged: onOffloadedByChanged,
  onOffloadedByFlushed: onOffloadedByChanged == null ? null : () {},
  onUndoRequested: onUndoRequested,
  onRenameRequested: onRenameRequested,
  onDeleteRequested: onDeleteRequested,
  onClosed: () {},
);

/// Build a change sheet over a camera, holding [reusable] and [others].
OcptOnSetCardChangeSheet _change({
  List<OcptMediaCardState> reusable = const [],
  List<OcptMediaCardState> others = const [],
  String? chosenCardId,
  bool isNoCardChosen = false,
  bool isNotFormatted = false,
  bool isOthersOpen = false,
  ValueChanged<OcptMediaCardState>? onCardChosen,
  ValueChanged<String>? onConfirmed,
}) => OcptOnSetCardChangeSheet(
  deviceLabel: 'A',
  kind: OcptRecordingDeviceKind.camera,
  reusable: reusable,
  others: others,
  chosenCardId: chosenCardId,
  isNoCardChosen: isNoCardChosen,
  isNotFormatted: isNotFormatted,
  isOthersOpen: isOthersOpen,
  proposedReelLabel: 'A003',
  firstClipNumber: 'A001C001',
  currentDate: null,
  dayDates: const {},
  onCardChosen: onCardChosen ?? (_) {},
  onNoCardChosen: () {},
  onNotFormattedSet: (_) {},
  onOthersToggled: () {},
  onNewCardRequested: () {},
  onConfirmed: onConfirmed ?? (_) {},
  onClosed: () {},
);

/// Run the widget tests of the sheets of the card tracking.
void main() {
  group('the option sheet', () {
    testWidgets('holds a switch and its sentence, and reads only when the switch is withheld', (
      tester,
    ) async {
      bool? chosen;
      await _mount(
        tester,
        OcptOnSetCardTrackingSheet(
          isTracking: false,
          onChanged: (value) => chosen = value,
          onClosed: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardTrackingSheet)));

      expect(find.text(tr.onSetCardsOptionHint), findsOneWidget);
      await tester.tap(find.byType(Switch));
      expect(chosen, isTrue);

      await _mount(
        tester,
        OcptOnSetCardTrackingSheet(isTracking: true, onChanged: null, onClosed: () {}),
      );
      expect(find.byType(Switch), findsNothing);
      expect(find.text(tr.onSetCardsOptionStateOn), findsOneWidget);
    });
  });

  group('the list', () {
    OcptOnSetCardsSheet list({
      required List<OcptMediaCardState> states,
      ValueChanged<String>? onCardOpened,
      VoidCallback? onAddRequested,
      Set<String> alertingCardIds = const {},
    }) => OcptOnSetCardsSheet(
      alertingCardIds: alertingCardIds,
      segment: OcptRecordingDeviceKind.camera,
      states: states,
      currentDate: null,
      dayDates: const {},
      departureText: null,
      onSegmentSelected: (_) {},
      onCardOpened: onCardOpened,
      onAddRequested: onAddRequested,
      onClosed: () {},
    );

    testWidgets('marks a card still in its device that the cards row counts', (tester) async {
      await _mount(
        tester,
        list(
          states: [_state('Card 1', OcptMediaCardStatus.inDevice, reel: _reel('A001'))],
          alertingCardIds: const {'Card 1'},
        ),
      );
      final context = tester.element(find.byType(OcptOnSetCardsSheet));

      final triangle = tester.widget<Icon>(find.byIcon(Icons.warning_amber_rounded));
      expect(triangle.color, Theme.of(context).colorScheme.error);
    });

    testWidgets('says a card in its device that rings the alert is to be offloaded, in order', (
      tester,
    ) async {
      await _mount(
        tester,
        list(
          states: [
            _state('Card 1', OcptMediaCardStatus.singleCopy, reel: _reel('A001', copies: 1)),
            _state('Card 2', OcptMediaCardStatus.inDevice, reel: _reel('A002'), device: _cameraA),
            _state('Card 3', OcptMediaCardStatus.toOffload, reel: _reel('A003')),
          ],
          alertingCardIds: const {'Card 2'},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardsSheet)));

      final order = [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          if ((text.data ?? '').startsWith('Card ')) text.data,
      ];
      expect(order, ['Card 2', 'Card 3', 'Card 1']);
      expect(
        find.text(
          tr.onSetCardsStateLine(
            '${tr.onSetCardsReasonToOffload}, ${tr.onSetCardsReasonInCamera('A')}',
            tr.onSetCardsReelWord('A002'),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('marks the first two states with a triangle and none is ever green', (
      tester,
    ) async {
      await _mount(
        tester,
        list(
          states: [
            _state('Card 1', OcptMediaCardStatus.toOffload, reel: _reel('A001')),
            _state('Card 2', OcptMediaCardStatus.singleCopy, reel: _reel('A002', copies: 1)),
            _state('Card 3', OcptMediaCardStatus.reusable),
          ],
          onCardOpened: (_) {},
          onAddRequested: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardsSheet)));

      final triangles = tester.widgetList<Icon>(find.byIcon(Icons.warning_amber_rounded)).toList();
      expect(triangles, hasLength(2));
      final context = tester.element(find.byType(OcptOnSetCardsSheet));
      expect(triangles[0].color, Theme.of(context).colorScheme.error);
      expect(triangles[1].color, ocptWarningColor(context));
      expect(find.text(tr.onSetCardsReasonNeverUsed), findsOneWidget);
      expect(find.text(tr.onSetCardsAdd), findsOneWidget);
    });

    testWidgets('says so in one sentence when no card is declared', (tester) async {
      await _mount(tester, list(states: const []));
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardsSheet)));

      expect(find.text(tr.onSetCardsEmpty), findsOneWidget);
    });

    testWidgets('read only, opens no card and offers no add button', (tester) async {
      await _mount(
        tester,
        list(states: [_state('Card 1', OcptMediaCardStatus.toOffload, reel: _reel('A001'))]),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardsSheet)));

      expect(find.text(tr.onSetCardsAdd), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });

  group('the record', () {
    testWidgets('asks for the offload of a reel to offload, and nothing else', (tester) async {
      var offloaded = 0;
      await _mount(
        tester,
        _record(
          _state('Card 1', OcptMediaCardStatus.toOffload, reel: _reel('B001')),
          reels: [_reel('B001')],
          onOffloaded: () => offloaded++,
          onRenameRequested: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardRecordSheet)));

      expect(find.text('Reel B001 · D1 · 8 clips'), findsOneWidget);
      await tester.tap(find.text(tr.onSetCardsActionOffloaded));
      expect(offloaded, 1);
      expect(find.text(tr.onSetCardsActionAddCopy), findsNothing);
      expect(find.text(tr.onSetCardsDelete), findsNothing);
    });

    testWidgets('says a card in its device that rings the alert is to be offloaded and where', (
      tester,
    ) async {
      await _mount(
        tester,
        _record(
          _state('Card 1', OcptMediaCardStatus.inDevice, reel: _reel('A001'), device: _cameraA),
          reels: [_reel('A001')],
          isAlerting: true,
          onOffloaded: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardRecordSheet)));

      expect(
        find.text(
          tr.onSetCardsStateLine(
            '${tr.onSetCardsReasonToOffload}, ${tr.onSetCardsReasonInCamera('A')}',
            tr.onSetCardsReelWord('A001'),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('offers one more copy for a single copy, with who offloaded it and the undo', (
      tester,
    ) async {
      await _mount(
        tester,
        _record(
          _state('Card 1', OcptMediaCardStatus.singleCopy, reel: _reel('B001', copies: 1)),
          reels: [_reel('B001', copies: 1)],
          onCopyAdded: () {},
          onUndoRequested: () {},
          onOffloadedByChanged: (_) {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardRecordSheet)));

      expect(find.text(tr.onSetCardsActionAddCopy), findsOneWidget);
      expect(find.text(tr.onSetCardsUndoLast), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Ana');
    });

    testWidgets('offers the offload of a card in a device next to the change of card', (
      tester,
    ) async {
      await _mount(
        tester,
        _record(
          _state('Card 1', OcptMediaCardStatus.inDevice, reel: _reel('B001')),
          reels: [_reel('B001')],
          onChangeRequested: () {},
          onOffloaded: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardRecordSheet)));

      expect(find.text(tr.onSetCardsActionChange), findsOneWidget);
      expect(find.text(tr.onSetCardsActionOffloaded), findsOneWidget);
    });

    testWidgets('puts a reusable card in a device, or says there is none to put it in', (
      tester,
    ) async {
      await _mount(
        tester,
        _record(_state('Card 1', OcptMediaCardStatus.reusable), onPutInDevice: () {}),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardRecordSheet)));
      expect(find.text(tr.onSetCardsActionPutInCamera), findsOneWidget);
      expect(find.text(tr.onSetCardsRecordNeverUsed), findsOneWidget);

      await _mount(
        tester,
        _record(
          _state(
            'Card S1',
            OcptMediaCardStatus.reusable,
            kind: OcptRecordingDeviceKind.soundRecorder,
          ),
          deviceCount: 0,
          onPutInDevice: () {},
        ),
      );
      expect(find.text(tr.onSetCardsNoRecorder), findsOneWidget);
      expect(find.text(tr.onSetCardsActionPutInRecorder), findsNothing);
    });

    testWidgets('under a read-only preview holds no button at all', (tester) async {
      await _mount(
        tester,
        _record(
          _state('Card 1', OcptMediaCardStatus.toOffload, reel: _reel('B001')),
          reels: [_reel('B001')],
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    });
  });

  group('the name', () {
    testWidgets('refuses a name another card carries, and hands over the one typed', (
      tester,
    ) async {
      String? named;
      await _mount(
        tester,
        OcptOnSetCardNameSheet(
          title: 'New card',
          initialLabel: 'Card 3',
          actionLabel: 'Add',
          isTaken: (label) => label.toLowerCase() == 'card 1',
          onSubmitted: (label) => named = label,
          onClosed: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardNameSheet)));

      await tester.enterText(find.byType(TextField), 'CARD 1');
      await tester.pumpAndSettle();
      expect(find.text(tr.onSetCardsNameTaken), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

      await tester.enterText(find.byType(TextField), ' Card 4 ');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      expect(named, 'Card 4');
    });
  });

  group('the change of card', () {
    final reusable = [
      _state('Card 4', OcptMediaCardStatus.reusable),
      _state('Card 1', OcptMediaCardStatus.reusable, reel: _reel('A001', copies: 2)),
    ];
    final others = [
      _state('Card 2', OcptMediaCardStatus.toOffload, reel: _reel('A002')),
      _state('Card 3', OcptMediaCardStatus.inDevice, reel: _reel('A003')),
    ];

    testWidgets('lists the cards that can be taken with why, and folds the others', (tester) async {
      await _mount(tester, _change(reusable: reusable, others: others));
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardChangeSheet)));

      expect(find.text(tr.onSetCardsChangeQuestionCamera('A')), findsOneWidget);
      expect(
        find.text(tr.onSetCardsChoiceLine('Card 4', tr.onSetCardsReasonNeverUsed)),
        findsOneWidget,
      );
      expect(
        find.text(tr.onSetCardsChoiceLine('Card 1', tr.onSetCardsReasonBackedUp)),
        findsOneWidget,
      );
      expect(find.text(tr.onSetCardsOthers(2)), findsOneWidget);
      expect(find.textContaining('Card 2'), findsNothing);
      expect(find.text(tr.onSetCardsNewCard), findsOneWidget);
      expect(find.text(tr.onSetCardsNoCard), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    });

    testWidgets('shows the cards of a device, not choosable, once the others are unfolded', (
      tester,
    ) async {
      var chosen = 0;
      await _mount(
        tester,
        _change(
          reusable: reusable,
          others: others,
          isOthersOpen: true,
          onCardChosen: (_) => chosen++,
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardChangeSheet)));

      await tester.tap(find.textContaining('Card 3'));
      expect(chosen, 0);
      await tester.tap(find.textContaining('Card 2'));
      expect(chosen, 1);
      expect(find.textContaining(tr.onSetCardsReasonInCamera('A')), findsOneWidget);
    });

    testWidgets('asks formatted or not for a card to offload, and hides the stepper when not', (
      tester,
    ) async {
      await _mount(
        tester,
        _change(reusable: reusable, others: others, isOthersOpen: true, chosenCardId: 'Card 2'),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardChangeSheet)));

      expect(find.text(tr.onSetCardsFormatted), findsOneWidget);
      expect(find.text(tr.onSetCardsNotFormatted(tr.onSetCardsReelWord('A002'))), findsOneWidget);
      expect(find.text('A003'), findsOneWidget);

      await _mount(
        tester,
        _change(
          reusable: reusable,
          others: others,
          isOthersOpen: true,
          chosenCardId: 'Card 2',
          isNotFormatted: true,
        ),
      );
      expect(find.text('A003'), findsNothing);
    });

    testWidgets('proposes the reel, which the stepper corrects, and confirms it', (tester) async {
      String? confirmed;
      await _mount(
        tester,
        _change(
          reusable: reusable,
          chosenCardId: 'Card 4',
          onConfirmed: (label) => confirmed = label,
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardChangeSheet)));

      expect(find.text('A003'), findsOneWidget);
      expect(find.text(tr.onSetCardsFormatted), findsNothing);
      await tester.tap(find.byTooltip(tr.onSetNewReelMoreTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.onSetCardsChanged));
      expect(confirmed, 'A004');
    });

    testWidgets('can follow no card, and still proposes the reel', (tester) async {
      await _mount(tester, _change(reusable: reusable, isNoCardChosen: true));
      final tr = Tr.of(tester.element(find.byType(OcptOnSetCardChangeSheet)));

      expect(find.text('A003'), findsOneWidget);
      expect(find.text(tr.onSetCardsChanged), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    });
  });
}
