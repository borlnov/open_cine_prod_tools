// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_attach_step.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import 'on_set_scenarios_test_doubles.dart';

/// A mode bloc whose reads can be made to fail, to see what a view does when the read that follows
/// its write does not come.
class _FlakyModeBloc extends OcptOnSetBloc {
  /// Whether [reload] answers that the read failed.
  bool isReloadFailing = false;

  /// Class constructor
  _FlakyModeBloc({
    required super.projectsManager,
    required super.propertiesManager,
    required super.routerManager,
  });

  /// Answer false while [isReloadFailing], else read as usual.
  @override
  Future<bool> reload(Set<OcptOnSetReloadScope> scopes) async =>
      !isReloadFailing && await super.reload(scopes);
}

/// An on-set service whose duration writes are refused.
class _RefusingOnSetService extends OcptOnSetService {
  /// Class constructor
  _RefusingOnSetService() : super(logger: const SilentLogger(), deviceId: _deviceId);

  /// Refuse as a database that cannot be written does.
  @override
  Future<OcptDatabaseOutcome> setTakeDuration({
    required OcptProjectDatabase database,
    required String takeId,
    required int durationMs,
  }) async => const OcptDatabaseOutcome(
    status: OcptDatabaseStatus.databaseError,
    extraInfo: "duration write intentionally refused for the test",
  );

  /// Get a fixed device id.
  static Future<String> _deviceId() async => 'device';
}

/// Run the tests of [OcptOnSetSoundOnlyBloc], event by event.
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

  /// Seed a day with one shot being shot, then build the loaded mode bloc and its sound-only view.
  Future<(_FlakyModeBloc, OcptOnSetSoundOnlyBloc, String, String)> buildLoaded() async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final modeBloc = _FlakyModeBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetSoundOnlyBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      now: () => DateTime.utc(2099, 3, 1, 9),
    );
    addTearDown(bloc.close);

    return (modeBloc, bloc, shotIds.first, dayId);
  }

  test("a lines take is created on the current shot, opened and timed", () async {
    final (modeBloc, bloc, shotId, _) = await buildLoaded();

    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.wildLines));
    final state = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);

    final take = modeBloc.state.takeById(state.openedTakeId!)!;
    expect(take.shotId, shotId);
    expect(take.isImprovisedSoundOnly, isTrue);
    expect(modeBloc.state.takesOf(shotId), isEmpty);
    expect(state.startedAtByTakeId.keys, contains(take.id));
    expect(modeBloc.state.panel, OcptOnSetPanel.soundOnly);
  });

  test("only lines can be judged or circled", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.ambience));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);

    bloc
      ..add(
        OcptOnSetSoundOnlyVerdictSelectedEvent(
          takeId: opened.openedTakeId!,
          verdict: OcptTakeVerdict.good,
        ),
      )
      ..add(OcptOnSetSoundOnlyCircledToggledEvent(takeId: opened.openedTakeId!));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final take = (await harness.readTakes()).single;
    expect(take.verdict, OcptTakeVerdict.undecided);
    expect(take.isCircled, isFalse);
  });

  test("the timer stop writes the duration, and the label is written after the debounce", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.wildLines));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    final takeId = opened.openedTakeId!;
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);

    bloc
      ..add(OcptOnSetSoundOnlyTimerStoppedEvent(takeId: takeId))
      ..add(OcptOnSetSoundOnlyLabelChangedEvent(takeId: takeId, label: "Birds"));
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.pendingLabels.isNotEmpty);
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.pendingLabels.isEmpty);

    final take = (await harness.readTakes()).single;
    expect(take.label, "Birds");
    expect(take.durationMs, 0);
  });

  test("a stopped sound take shows its measured time until the stored take carries it", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.wildLines));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    final takeId = opened.openedTakeId!;
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.startedAtByTakeId.isNotEmpty);

    final seen = <OcptOnSetSoundOnlyState>[];
    final subscription = bloc.stream.listen(seen.add);
    addTearDown(subscription.cancel);
    bloc.add(OcptOnSetSoundOnlyTimerStoppedEvent(takeId: takeId));
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.startedAtByTakeId.isEmpty);
    await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.stoppedDurationMsByTakeId.isEmpty,
    );

    final stopped = seen.firstWhere((state) => state.startedAtByTakeId.isEmpty);
    expect(stopped.stoppedDurationMsByTakeId.keys, [takeId]);
  });

  test("a sound take stopped whose write failed shows no time and is not held", () async {
    final (modeBloc, _, _, _) = await buildLoaded();
    final bloc = OcptOnSetSoundOnlyBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      onSetService: _RefusingOnSetService(),
      now: () => DateTime.utc(2099, 3, 1, 9),
    );
    addTearDown(bloc.close);
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.wildLines));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    final takeId = opened.openedTakeId!;
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);

    bloc.add(OcptOnSetSoundOnlyTimerStoppedEvent(takeId: takeId));
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.hasWriteError);

    expect(bloc.state.stoppedDurationMsByTakeId, isEmpty);
  });

  test("a sound time saved but not read back is held until the next read", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.wildLines));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    final takeId = opened.openedTakeId!;
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);
    modeBloc.isReloadFailing = true;

    bloc.add(OcptOnSetSoundOnlyTimerStoppedEvent(takeId: takeId));
    await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.stoppedDurationMsByTakeId.isNotEmpty,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect((await harness.readTakes()).single.durationMs, 0);
    expect(bloc.state.stoppedDurationMsByTakeId.keys, [takeId]);

    modeBloc.isReloadFailing = false;
    final _ = await modeBloc.reload({OcptOnSetReloadScope.onSet});
    await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.stoppedDurationMsByTakeId.isEmpty,
    );
  });

  test("the sequences ticked are attached together, and a chip's cross takes one off", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.ambience));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    final takeId = opened.openedTakeId!;
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);
    final sceneIds = modeBloc.state.shotLists
        .expand((list) => list.sequences)
        .map((sequence) => sequence.id)
        .toList();
    expect(sceneIds, isNotEmpty);

    bloc.add(const OcptOnSetSoundOnlyAttachStepOpenedEvent(step: OcptOnSetAttachStep.scenes));
    await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.attachStep == OcptOnSetAttachStep.scenes,
    );
    for (final sceneId in sceneIds) {
      bloc.add(OcptOnSetSoundOnlySceneToggledEvent(sceneId: sceneId));
    }
    bloc.add(const OcptOnSetSoundOnlyScenesConfirmedEvent());
    final attached = await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takeById(takeId)!.sceneIds.length == sceneIds.length,
    );
    expect(attached.takeById(takeId)!.sceneIds.toSet(), sceneIds.toSet());

    bloc.add(
      OcptOnSetSoundOnlyAttachmentRemovedEvent(
        takeId: takeId,
        attachment: OcptOnSetAttachmentKind.scene,
        sceneId: sceneIds.first,
      ),
    );
    final detached = await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takeById(takeId)!.sceneIds.length == sceneIds.length - 1,
    );
    expect(detached.takeById(takeId)!.sceneIds, isNot(contains(sceneIds.first)));
  });

  test("deleting the take closes its sheet and buries the row", () async {
    final (modeBloc, bloc, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetSoundOnlyCreatedEvent(kind: OcptSoundOnlyKind.roomTone));
    final opened = await waitFor<OcptOnSetSoundOnlyState>(
      bloc,
      (state) => state.openedTakeId != null,
    );
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isNotEmpty);

    bloc.add(OcptOnSetSoundOnlyDeletedEvent(takeId: opened.openedTakeId!));
    await waitFor<OcptOnSetSoundOnlyState>(bloc, (state) => state.openedTakeId == null);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.soundOnlyTakes.isEmpty);

    expect(await harness.readTakes(), isEmpty);
  });
}
