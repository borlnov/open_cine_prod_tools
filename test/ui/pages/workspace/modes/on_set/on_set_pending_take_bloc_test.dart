// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show TableUpdate, Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of the first take of the shot being shot, shown ready and created by the first
/// gesture made on it.
void main() {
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

  /// Seed a day of two shots, the first being shot with no take, then build the loaded mode bloc
  /// and the views that write on a take, once the pending take is read.
  Future<
    ({
      OcptOnSetBloc mode,
      OcptOnSetTakesBloc takes,
      OcptOnSetMediaBloc media,
      OcptOnSetTagsBloc tags,
      List<String> shotIds,
      String dayId,
    })
  >
  buildLoaded({bool isDesignated = true}) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    if (isDesignated) {
      await harness.designate(dayId, shotIds.first);
    }
    final mode = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(mode.close);
    await waitFor<OcptOnSetState>(
      mode,
      (state) => !state.isLoading && (!isDesignated || state.pendingTake != null),
    );
    final takes = OcptOnSetTakesBloc(modeBloc: mode, projectsManager: harness.projectsManager);
    addTearDown(takes.close);
    final media = OcptOnSetMediaBloc(modeBloc: mode, projectsManager: harness.projectsManager);
    addTearDown(media.close);
    final tags = OcptOnSetTagsBloc(modeBloc: mode, projectsManager: harness.projectsManager);
    addTearDown(tags.close);

    return (mode: mode, takes: takes, media: media, tags: tags, shotIds: shotIds, dayId: dayId);
  }

  test("a shot being shot with no take shows its first take ready, written by nothing", () async {
    final loaded = await buildLoaded();

    final pending = loaded.mode.state.pendingTake!;
    expect(pending.take.takeNumber, 1);
    expect(pending.take.shotId, loaded.shotIds.first);
    expect(pending.take.shootingDayId, loaded.dayId);
    // The devices line carries the numbers the take would get.
    expect(pending.media.linesOf(pending.take.id), isNotEmpty);
    expect(loaded.mode.state.shownPendingTake, pending);
    // Looking wrote nothing, and nothing counts it.
    expect(await harness.readTakes(), isEmpty);
    expect(loaded.mode.state.takesOf(loaded.shotIds.first), isEmpty);
    expect(loaded.mode.state.hasAnyTake, isFalse);
    expect(loaded.mode.state.media.devices, isEmpty);
    expect(loaded.mode.state.takeById(pending.take.id), pending.take);
  });

  test(
    "no take is shown ready while no shot is being shot, or for a shot only looked at",
    () async {
      final loaded = await buildLoaded(isDesignated: false);
      expect(loaded.mode.state.pendingTake, isNull);

      await harness.designate(loaded.dayId, loaded.shotIds.first);
      await loaded.mode.reload({OcptOnSetReloadScope.onSet});
      await waitFor<OcptOnSetState>(loaded.mode, (state) => state.pendingTake != null);

      loaded.mode.add(OcptOnSetShotConsultedEvent(shotId: loaded.shotIds.last));
      final consulted = await waitFor<OcptOnSetState>(loaded.mode, (state) => state.isConsulting);
      expect(consulted.shownPendingTake, isNull);
    },
  );

  test("a validated shot with no take shows none ready", () async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.projectsManager.shotListService
        .updateShot(
          database: harness.database,
          shotId: shotIds.first,
          status: const Value(OcptShotStatus.shot),
        )
        .okOrFail;
    final mode = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(mode.close);
    await waitFor<OcptOnSetState>(mode, (state) => !state.isLoading);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(mode.state.pendingTake, isNull);
  });

  test("the first verdict creates the take and applies, in one action", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.takes.add(OcptOnSetTakeVerdictSelectedEvent(takeId: id, verdict: OcptTakeVerdict.good));
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    final takes = await harness.readTakes();
    expect(takes, hasLength(1));
    expect(takes.single.id, id);
    expect(takes.single.verdict, OcptTakeVerdict.good);
    expect(state.takesOf(loaded.shotIds.first).single.verdict, OcptTakeVerdict.good);
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.pendingTake == null);
  });

  test("the third verdict as the first gesture creates the take partly good", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.takes.add(
      OcptOnSetTakeVerdictSelectedEvent(takeId: id, verdict: OcptTakeVerdict.partial),
    );
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    final takes = await harness.readTakes();
    expect(takes, hasLength(1));
    expect(takes.single.id, id);
    expect(takes.single.verdict, OcptTakeVerdict.partial);
    expect(state.takesOf(loaded.shotIds.first).single.verdict, OcptTakeVerdict.partial);
  });

  test("the third opinion on a device as the first gesture, then taken back", () async {
    final loaded = await buildLoaded();
    final pending = loaded.mode.state.pendingTake!;
    final camera = pending.media.camerasOf(pending.take.id).single;

    loaded.media.add(
      OcptOnSetMediaVerdictSelectedEvent(
        takeId: pending.take.id,
        deviceId: camera.id,
        verdict: OcptTakeVerdict.partial,
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(
      loaded.mode.state.media.lineOf(pending.take.id, camera.id)!.verdict,
      OcptTakeVerdict.partial,
    );

    loaded.media.add(
      OcptOnSetMediaVerdictSelectedEvent(
        takeId: pending.take.id,
        deviceId: camera.id,
        verdict: OcptTakeVerdict.partial,
      ),
    );
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) =>
          state.media.lineOf(pending.take.id, camera.id)?.verdict == OcptTakeVerdict.undecided,
    );
  });

  test("the first circle creates the take circled", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.takes.add(OcptOnSetTakeCircledToggledEvent(takeId: id));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    expect((await harness.readTakes()).single.isCircled, isTrue);
  });

  test("starting the timer on the first take creates it and times it", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.takes.add(OcptOnSetTakeTimerStartedEvent(takeId: id));
    await waitFor<OcptOnSetTakesState>(
      loaded.takes,
      (state) => state.startedAtByTakeId.containsKey(id),
    );

    final takes = await harness.readTakes();
    expect(takes.map((take) => take.id), [id]);
    expect(takes.single.durationMs, isNull);

    // Stopping writes the duration on the take that exists.
    loaded.takes.add(OcptOnSetTakeTimerStoppedEvent(takeId: id));
    await waitFor<OcptOnSetTakesState>(
      loaded.takes,
      (state) => !state.startedAtByTakeId.containsKey(id),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.takeById(id)?.durationMs != null);
  });

  test("the add gesture on the first take makes sure it exists, number one", () async {
    final loaded = await buildLoaded();

    loaded.takes.add(const OcptOnSetTakeAddedEvent());
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    expect([for (final take in await harness.readTakes()) take.takeNumber], [1]);
  });

  test("the number asked for is the one the first take carries", () async {
    final loaded = await buildLoaded();

    loaded.takes.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 7));
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.pendingTake?.take.takeNumber == 7,
    );

    expect(state.askedTakeNumber, 7);
    loaded.takes.add(OcptOnSetTakeCircledToggledEvent(takeId: state.pendingTake!.take.id));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );
    expect([for (final take in await harness.readTakes()) take.takeNumber], [7]);
  });

  test("a note on the first take creates it with the note", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.tags.add(OcptOnSetTagsOpenedEvent(takeId: id));
    await waitFor(loaded.tags, (state) => state.openedTakeId == id);
    // Opening the sheet wrote nothing.
    expect(await harness.readTakes(), isEmpty);

    loaded.tags.add(const OcptOnSetTagsTypedEvent(text: 'wind in the trees'));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.tags.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.tags.single.takeId, id);
  });

  test("a note chosen from the vocabulary creates the take too", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.tags.add(OcptOnSetTagsOpenedEvent(takeId: id));
    await waitFor(loaded.tags, (state) => state.openedTakeId == id);
    loaded.tags.add(
      OcptOnSetTagsChoiceSelectedEvent(
        choice: OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf('framing')!),
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.tags.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
  });

  test("the opinion on a device creates the take with that opinion", () async {
    final loaded = await buildLoaded();
    final pending = loaded.mode.state.pendingTake!;
    final camera = pending.media.camerasOf(pending.take.id).single;

    loaded.media.add(
      OcptOnSetMediaVerdictSelectedEvent(
        takeId: pending.take.id,
        deviceId: camera.id,
        verdict: OcptTakeVerdict.noGood,
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(
      loaded.mode.state.media.lineOf(pending.take.id, camera.id)!.verdict,
      OcptTakeVerdict.noGood,
    );
  });

  test("a number typed on a device line creates the take with that number", () async {
    final loaded = await buildLoaded();
    final pending = loaded.mode.state.pendingTake!;
    final camera = pending.media.camerasOf(pending.take.id).single;

    loaded.media.add(
      OcptOnSetMediaNumberTypedEvent(
        takeId: pending.take.id,
        deviceId: camera.id,
        fileNumber: 'C042',
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.media.lineOf(pending.take.id, camera.id)!.fileNumber, 'C042');
  });

  test("with or without sound creates the take with that choice", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.media.add(OcptOnSetMediaTakeSoundSetEvent(takeId: id, hasSound: false));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    expect((await harness.readTakes()).single.isMos, isTrue);
  });

  test("opening the sheet of the devices writes nothing, and leaving it neither", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.media.add(OcptOnSetMediaSheetOpenedEvent(takeId: id));
    await waitFor(loaded.media, (state) => state.sheetTakeId == id);
    loaded.media.add(const OcptOnSetMediaSheetCloseRequestedEvent());
    await waitFor(loaded.media, (state) => state.sheetTakeId == null);

    expect(await harness.readTakes(), isEmpty);
    expect(loaded.mode.state.pendingTake, isNotNull);
    expect(loaded.mode.state.media.devices, isEmpty);
  });

  test("deleting the last take brings the shot back to the first take ready", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    loaded.takes.add(OcptOnSetTakeCircledToggledEvent(takeId: id));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    loaded.takes.add(OcptOnSetTakeDeletedEvent(takeId: id));
    final back = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isEmpty && state.pendingTake != null,
    );

    // The take is not counted anywhere, and the one ready is a fresh one.
    expect(back.pendingTake!.take.id, id);
    expect(back.pendingTake!.take.isCircled, isFalse);
    expect(back.hasAnyTake, isFalse);
    expect(await harness.readTakes(), isEmpty);
  });

  test("a take another device made meanwhile is left as it is by the first gesture", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    // The other device creates the take, circles and times it, which this one has not read yet.
    final otherId = await harness.seedTake(loaded.dayId, loaded.shotIds.first);
    await harness.projectsManager.onSetService
        .setTakeCircled(database: harness.database, takeId: otherId, isCircled: true)
        .okOrFail;
    await harness.projectsManager.onSetService
        .setTakeDuration(database: harness.database, takeId: otherId, durationMs: 3000)
        .okOrFail;
    expect(otherId, id);

    loaded.takes.add(OcptOnSetTakeVerdictSelectedEvent(takeId: id, verdict: OcptTakeVerdict.good));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    final takes = await harness.readTakes();
    expect(takes, hasLength(1));
    expect(takes.single.verdict, OcptTakeVerdict.good);
    expect(takes.single.isCircled, isTrue);
    expect(takes.single.durationMs, 3000);
  });

  /// Get the id of the camera the pending take of [loaded] would be shot with.
  String cameraOf(OcptOnSetState state) {
    final pending = state.pendingTake!;

    return pending.media.camerasOf(pending.take.id).first.id;
  }

  test("a lens typed on the first take creates it with that lens", () async {
    final loaded = await buildLoaded();
    final pending = loaded.mode.state.pendingTake!;
    final cameraId = cameraOf(loaded.mode.state);

    loaded.media.add(
      OcptOnSetMediaLensSetEvent(takeId: pending.take.id, deviceId: cameraId, lens: '35mm'),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.media.lineOf(pending.take.id, cameraId)!.lens, '35mm');
  });

  test("a camera added to the first take creates it with both cameras", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;

    loaded.media.add(OcptOnSetMediaCameraCreatedEvent(takeId: id, label: 'B'));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.mediaForTake(id).camerasOf(id).length == 2,
    );

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.media.camerasOf(id), hasLength(2));
  });

  test("a new reel started on the first take creates it on that reel", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    final cameraId = cameraOf(loaded.mode.state);

    loaded.media.add(
      OcptOnSetMediaNewReelStartedEvent(takeId: id, deviceId: cameraId, reelLabel: 'A009'),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    final line = loaded.mode.state.media.lineOf(id, cameraId)!;
    expect(loaded.mode.state.media.loadOf(line.loadId)?.label, 'A009');
  });

  test("a number verified on the first take creates it with the number locked", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    final cameraId = cameraOf(loaded.mode.state);

    loaded.media.add(OcptOnSetMediaVerificationToggledEvent(takeId: id, deviceId: cameraId));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.media.lineOf(id, cameraId)!.isVerified, isTrue);
  });

  test("a microphone saved on the recorder of the first take creates it", () async {
    final loaded = await buildLoaded();
    final pending = loaded.mode.state.pendingTake!;
    final recorder = pending.media.devices
        .firstWhere((device) => device.kind == OcptRecordingDeviceKind.soundRecorder)
        .id;

    loaded.media.add(OcptOnSetMediaSheetOpenedEvent(takeId: pending.take.id));
    await waitFor(loaded.media, (state) => state.sheetTakeId == pending.take.id);
    loaded.media.add(
      OcptOnSetMediaInputSavedEvent(
        deviceId: recorder,
        inputId: null,
        label: 'Lav',
        kind: OcptMicKind.lavalier,
        roleId: null,
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.inputs.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    expect(loaded.mode.state.media.devices.any((device) => device.id == recorder), isTrue);
  });

  test(
    "a card change on the first take of a project with no device reads the take's devices",
    () async {
      final loaded = await buildLoaded();
      final id = loaded.mode.state.pendingTake!.take.id;
      final cameraId = cameraOf(loaded.mode.state);
      final cards = OcptOnSetCardsBloc(
        modeBloc: loaded.mode,
        projectsManager: harness.projectsManager,
      );
      addTearDown(cards.close);
      loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.cards));
      await waitFor<OcptOnSetState>(loaded.mode, (state) => state.panel == OcptOnSetPanel.cards);

      cards.add(OcptOnSetCardsChangeRequestedEvent(deviceId: cameraId, takeId: id));
      await waitFor<OcptOnSetCardsState>(
        cards,
        (state) => state.subSheet == OcptOnSetCardsSubSheet.change,
      );
      // A reload while the sheet is open must not close it: the project holds no device yet.
      await loaded.mode.reload({OcptOnSetReloadScope.onSet});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(cards.state.subSheet, OcptOnSetCardsSubSheet.change);
      expect(loaded.mode.state.mediaForTake(id).deviceOf(cameraId), isNotNull);

      cards.add(const OcptOnSetCardsNoCardChosenEvent());
      cards.add(const OcptOnSetCardsCardChangedEvent(reelLabel: 'A001'));
      await waitFor<OcptOnSetState>(
        loaded.mode,
        (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
      );
      expect(await harness.readTakes(), hasLength(1));
    },
  );

  test("a write that cannot be done leaves no take and tells it", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    // The shot disappears under the display, as another device deleting it would do.
    await harness.projectsManager.shotListService
        .deleteShot(database: harness.database, shotId: loaded.shotIds.first)
        .okOrFail;

    loaded.takes.add(OcptOnSetTakeVerdictSelectedEvent(takeId: id, verdict: OcptTakeVerdict.good));
    await waitFor<OcptOnSetTakesState>(loaded.takes, (state) => state.hasWriteError);

    expect(await harness.readTakes(), isEmpty);
  });

  test("looking at a shot causes no table notification", () async {
    final loaded = await buildLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final updates = <Set<TableUpdate>>[];
    final subscription = harness.database.tableUpdates().listen(updates.add);
    addTearDown(subscription.cancel);

    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    loaded.mode.add(OcptOnSetShotConsultedEvent(shotId: loaded.shotIds.last));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.isConsulting);
    loaded.mode.add(const OcptOnSetLiveRestoredEvent());
    await waitFor<OcptOnSetState>(loaded.mode, (state) => !state.isConsulting);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(updates, isEmpty);
  });

  test("a designation emits the new shot and its ready take together", () async {
    final loaded = await buildLoaded(isDesignated: false);
    final seen = <OcptOnSetState>[];
    final subscription = loaded.mode.stream.listen(seen.add);
    addTearDown(subscription.cancel);

    await harness.designate(loaded.dayId, loaded.shotIds.first);
    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.pendingTake != null);

    final withShot = seen.where((state) => state.liveShot?.id == loaded.shotIds.first);
    expect(withShot, isNotEmpty);
    expect(withShot.every((state) => state.pendingTake != null), isTrue);
  });

  test(
    "a sheet kept open on the ready take writes on it when another shot is designated",
    () async {
      final loaded = await buildLoaded();
      final id = loaded.mode.state.pendingTake!.take.id;
      loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.notes));
      await waitFor<OcptOnSetState>(loaded.mode, (state) => state.panel == OcptOnSetPanel.notes);
      loaded.tags.add(OcptOnSetTagsOpenedEvent(takeId: id));
      await waitFor(loaded.tags, (state) => state.openedTakeId == id);

      // Another device designates the other shot meanwhile.
      await harness.designate(loaded.dayId, loaded.shotIds.last);
      await loaded.mode.reload({OcptOnSetReloadScope.onSet});
      await waitFor<OcptOnSetState>(
        loaded.mode,
        (state) => state.liveShot?.id == loaded.shotIds.last,
      );
      expect(loaded.mode.state.takeById(id), isNotNull);

      loaded.tags.add(const OcptOnSetTagsTypedEvent(text: 'kept'));
      await waitFor<OcptOnSetState>(loaded.mode, (state) => state.tags.isNotEmpty);

      final takes = await harness.readTakes();
      expect(takes.single.id, id);
      expect(takes.single.shotId, loaded.shotIds.first);
      expect(takes.single.shootingDayId, loaded.dayId);
      expect(loaded.mode.state.tags.single.takeId, id);
    },
  );

  test("the timer started on a take another device timed meanwhile times the next one", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    final otherId = await harness.seedTake(loaded.dayId, loaded.shotIds.first);
    await harness.projectsManager.onSetService
        .setTakeDuration(database: harness.database, takeId: otherId, durationMs: 3000)
        .okOrFail;
    expect(otherId, id);

    loaded.takes.add(OcptOnSetTakeTimerStartedEvent(takeId: id));
    await waitFor<OcptOnSetTakesState>(loaded.takes, (state) => state.startedAtByTakeId.isNotEmpty);

    final takes = await harness.readTakes();
    expect([for (final take in takes) take.takeNumber], [1, 2]);
    expect(takes.first.durationMs, 3000);
    expect(takes.last.durationMs, isNull);
    expect(loaded.takes.state.startedAtByTakeId.keys, [takes.last.id]);
  });

  test("the number asked for is forgotten when the shot being shot changes", () async {
    final loaded = await buildLoaded();
    loaded.takes.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 7));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.pendingTake?.take.takeNumber == 7);

    await harness.designate(loaded.dayId, loaded.shotIds.last);
    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.liveShot?.id == loaded.shotIds.last && state.pendingTake != null,
    );

    expect(state.pendingTake!.take.takeNumber, 1);
  });

  test("the number asked for is forgotten once a gesture saved the take", () async {
    final loaded = await buildLoaded();
    loaded.takes.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 7));
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.pendingTake?.take.takeNumber == 7,
    );
    loaded.takes.add(OcptOnSetTakeCircledToggledEvent(takeId: state.pendingTake!.take.id));
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.first).isNotEmpty,
    );

    await waitFor<OcptOnSetTakesState>(loaded.takes, (state) => state.skipToNumber == null);
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.askedTakeNumber == null);
  });

  test("the number asked for on a shot never reaches the takes of another one", () async {
    final loaded = await buildLoaded();
    final firstOfOther = await harness.seedTake(loaded.dayId, loaded.shotIds.last);
    loaded.takes.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 7));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.pendingTake?.take.takeNumber == 7);

    await harness.designate(loaded.dayId, loaded.shotIds.last);
    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.liveShot?.id == loaded.shotIds.last,
    );
    await waitFor<OcptOnSetTakesState>(loaded.takes, (state) => state.skipToNumber == null);
    loaded.takes.add(const OcptOnSetTakeAddedEvent());
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.takesOf(loaded.shotIds.last).length == 2,
    );

    final takes = await harness.readTakes();
    expect(takes.first.id, firstOfOther);
    expect([for (final take in takes) take.takeNumber], [1, 2]);
  });

  test(
    "a timer started on a take that is neither saved nor ready tells it and times nothing",
    () async {
      final loaded = await buildLoaded();
      final id = loaded.mode.state.pendingTake!.take.id;
      await harness.designate(loaded.dayId, loaded.shotIds.last);
      await loaded.mode.reload({OcptOnSetReloadScope.onSet});
      await waitFor<OcptOnSetState>(
        loaded.mode,
        (state) => state.liveShot?.id == loaded.shotIds.last,
      );

      loaded.takes.add(OcptOnSetTakeTimerStartedEvent(takeId: id));
      final state = await waitFor<OcptOnSetTakesState>(
        loaded.takes,
        (state) => state.hasWriteError,
      );

      expect(state.startedAtByTakeId, isEmpty);
      expect(await harness.readTakes(), isEmpty);
    },
  );

  test("a sheet opened over another keeps the ready take of each", () async {
    final loaded = await buildLoaded();
    final first = loaded.mode.state.pendingTake!.take.id;
    loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.notes));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.panel == OcptOnSetPanel.notes);
    await harness.designate(loaded.dayId, loaded.shotIds.last);
    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    final moved = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.liveShot?.id == loaded.shotIds.last && state.pendingTake != null,
    );
    final second = moved.pendingTake!.take.id;

    // The devices sheet opens on the take of the new shot, which then changes again.
    loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.devices));
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.panel == OcptOnSetPanel.devices);
    await harness.designate(loaded.dayId, loaded.shotIds.first);
    await loaded.mode.reload({OcptOnSetReloadScope.onSet});
    final back = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.liveShot?.id == loaded.shotIds.first,
    );

    expect(back.takeById(second)?.id, second);
    expect(back.takeById(first)?.id, first);

    loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.devices));
    final closed = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.panel == OcptOnSetPanel.none,
    );
    expect(closed.takeById(second), isNull);
  });

  test("a read-only state keeps no ready take under its sheet", () async {
    final loaded = await buildLoaded();
    final id = loaded.mode.state.pendingTake!.take.id;
    loaded.mode.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.notes));
    final open = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.panel == OcptOnSetPanel.notes,
    );

    expect(open.takeById(id), isNotNull);
    expect(open.copyWith(isReadOnly: true).takeById(id), isNull);
  });
}
