// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetCardsBloc], event by event.
void main() {
  const quiet = OcptMediaCardsSummaryLevel.quiet;
  const none = OcptMediaCardsSummaryLevel.none;
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<S> waitFor<S>(Bloc<Object?, S> bloc, bool Function(S) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  Future<OcptOnSetMedia> readMedia() =>
      harness.projectsManager.onSetMediaService.loadMedia(database: harness.database).valueOrFail;

  /// Seed a day with a shot being shot and one take, declare [cardCount] cards (the first on the
  /// reel of the take) and build the loaded mode bloc and its cards bloc.
  Future<(OcptOnSetBloc, OcptOnSetCardsBloc, String)> buildLoaded({
    int cardCount = 2,
    bool tracks = true,
  }) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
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

    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetCardsBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
    );
    addTearDown(bloc.close);

    return (modeBloc, bloc, takeId);
  }

  test('the mode sums up the cards of each trade once, against the day followed', () async {
    final (modeBloc, _, _) = await buildLoaded();

    // Card 1 sits in the camera, card 2 was never used: nothing asks anything.
    expect(modeBloc.state.cardsSummaryOf(OcptRecordingDeviceKind.camera).level, quiet);
    expect(modeBloc.state.cardsSummaryOf(OcptRecordingDeviceKind.soundRecorder).level, none);
    expect(
      identical(
        modeBloc.state.cardsSummaryOf(OcptRecordingDeviceKind.camera),
        modeBloc.state.cardsSummaryOf(OcptRecordingDeviceKind.camera),
      ),
      isTrue,
    );
  });

  test('the option is written for the whole crew and read back by the mode', () async {
    final (modeBloc, bloc, _) = await buildLoaded(cardCount: 0, tracks: false);
    expect(modeBloc.state.tracksMediaOffload, isFalse);

    bloc.add(const OcptOnSetCardsTrackingSetEvent(tracks: true));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.tracksMediaOffload);

    expect((await readMedia()).tracksMediaOffload, isTrue);
  });

  test(
    'opening the list shows the panel on the segment asked, and reads who this device is',
    () async {
      final (modeBloc, bloc, _) = await buildLoaded();

      bloc.add(const OcptOnSetCardsOpenedEvent(kind: OcptRecordingDeviceKind.soundRecorder));
      final state = await waitFor<OcptOnSetCardsState>(
        bloc,
        (state) => state.ownDeviceId.isNotEmpty,
      );
      await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.cards);

      expect(state.segment, OcptRecordingDeviceKind.soundRecorder);
      expect(state.isListReadOnly, isFalse);
      expect(state.subSheet, OcptOnSetCardsSubSheet.none);
    },
  );

  test('a list opened read only opens no card and adds none', () async {
    final (_, bloc, _) = await buildLoaded();
    final cardId = (await readMedia()).cards.first.id;

    bloc.add(
      const OcptOnSetCardsOpenedEvent(kind: OcptRecordingDeviceKind.camera, isReadOnly: true),
    );
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isListReadOnly);
    bloc.add(OcptOnSetCardsCardOpenedEvent(cardId: cardId));
    bloc.add(const OcptOnSetCardsAddRequestedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(bloc.state.subSheet, OcptOnSetCardsSubSheet.none);
  });

  test(
    'a card is added in the open segment, a duplicate name is refused, and back goes up',
    () async {
      final (_, bloc, _) = await buildLoaded();
      bloc.add(const OcptOnSetCardsOpenedEvent(kind: OcptRecordingDeviceKind.camera));
      await waitFor<OcptOnSetCardsState>(bloc, (state) => state.ownDeviceId.isNotEmpty);

      bloc.add(const OcptOnSetCardsAddRequestedEvent());
      await waitFor<OcptOnSetCardsState>(
        bloc,
        (state) => state.subSheet == OcptOnSetCardsSubSheet.add,
      );
      bloc.add(const OcptOnSetCardsCardAddedEvent(label: ' card 1 '));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await readMedia()).cards, hasLength(2));

      bloc.add(const OcptOnSetCardsCardAddedEvent(label: 'Card 3'));
      await waitFor<OcptOnSetCardsState>(
        bloc,
        (state) => state.subSheet == OcptOnSetCardsSubSheet.none,
      );
      expect((await readMedia()).cards.map((card) => card.label), contains('Card 3'));
    },
  );

  test('who offloaded a reel is written once the typing pauses, or when it is flushed', () async {
    final (_, bloc, _) = await buildLoaded();
    var media = await readMedia();
    final reel = media.loads.firstWhere((OcptMediaLoad load) => load.label == 'A001');
    bloc.add(OcptOnSetCardsReelOffloadedEvent(reelId: reel.id, offloadedBy: 'Ana'));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    bloc.add(OcptOnSetCardsOffloadedByChangedEvent(reelId: reel.id, offloadedBy: 'Anaïs'));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.pendingOffloadedBy.isNotEmpty);
    expect(bloc.state.pendingOffloadedBy[reel.id], 'Anaïs');

    await bloc.flushPendingWritesWithoutState();
    media = await readMedia();
    expect(media.loads.firstWhere((OcptMediaLoad load) => load.id == reel.id).offloadedBy, 'Anaïs');
  });

  test('the change of card keeps the choice, asks for the new card, and writes it', () async {
    final (_, bloc, takeId) = await buildLoaded();
    final media = await readMedia();
    final device = media.devices.first;
    final second = media.cards[1];

    bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: device.id, takeId: takeId));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isChangingForTake(takeId));
    expect(bloc.state.isChangingBetweenTakes, isFalse);

    bloc.add(const OcptOnSetCardsNewCardRequestedEvent());
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isAddingFromChange);
    bloc.add(const OcptOnSetCardsBackRequestedEvent());
    await waitFor<OcptOnSetCardsState>(
      bloc,
      (state) => state.subSheet == OcptOnSetCardsSubSheet.change,
    );

    bloc.add(OcptOnSetCardsCardChosenEvent(cardId: second.id));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.chosenCardId == second.id);
    bloc.add(const OcptOnSetCardsCardChangedEvent(reelLabel: 'A002'));
    final state = await waitFor<OcptOnSetCardsState>(
      bloc,
      (state) => state.subSheet == OcptOnSetCardsSubSheet.none && state.departure != null,
    );

    // The card that left before it was offloaded is told once, for the take it was changed for.
    expect(state.departure!.cardLabel, 'Card 1');
    expect(state.departure!.reelLabel, 'A001');
    expect(state.departure!.takeId, takeId);
    final after = await readMedia();
    expect(after.loads.any((OcptMediaLoad load) => load.cardId == second.id), isTrue);
  });

  test('a card put in a device from the list, between two takes, carries no take', () async {
    final (_, bloc, _) = await buildLoaded();
    final media = await readMedia();
    final device = media.devices.first;

    bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: device.id, cardId: media.cards[1].id));
    final state = await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isChangingBetweenTakes);

    expect(state.takeId, isNull);
    expect(state.chosenCardId, media.cards[1].id);
  });

  test('an empty card corrected between two takes is not said to leave for the offload', () async {
    final (_, bloc, _) = await buildLoaded(cardCount: 3);
    final media = await readMedia();
    final device = media.devices.first;

    bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: device.id, cardId: media.cards[1].id));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isChangingBetweenTakes);
    bloc.add(const OcptOnSetCardsCardChangedEvent(reelLabel: 'A002'));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.departure?.cardLabel == 'Card 1');

    // The second card was put in by mistake and shot nothing: the third one takes its reel over.
    bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: device.id, cardId: media.cards[2].id));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isChangingBetweenTakes);
    bloc.add(const OcptOnSetCardsCardChangedEvent(reelLabel: 'A002'));
    final state = await waitFor<OcptOnSetCardsState>(
      bloc,
      (state) => state.subSheet == OcptOnSetCardsSubSheet.none,
    );

    expect(state.departure, isNull);
    final after = await readMedia();
    expect(after.loads.singleWhere((load) => load.label == 'A002').cardId, media.cards[2].id);
  });

  test('no card at all can be chosen, and choosing one takes the other back', () async {
    final (_, bloc, takeId) = await buildLoaded();
    final media = await readMedia();
    bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: media.devices.first.id, takeId: takeId));
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isChangingForTake(takeId));

    bloc.add(const OcptOnSetCardsNoCardChosenEvent());
    await waitFor<OcptOnSetCardsState>(bloc, (state) => state.isNoCardChosen);
    bloc.add(OcptOnSetCardsCardChosenEvent(cardId: media.cards[1].id));
    final state = await waitFor<OcptOnSetCardsState>(bloc, (state) => !state.isNoCardChosen);

    expect(state.chosenCardId, media.cards[1].id);
  });
}
