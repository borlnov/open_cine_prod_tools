// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetTakesBloc], event by event.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The clock of the bloc under test: it moves only when a test moves it.
  var clock = DateTime.utc(2099, 3, 1, 9);

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<S> waitFor<S>(Bloc<Object?, S> bloc, bool Function(S) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Seed a day with two shots, the first one being shot, then build the loaded mode bloc and its
  /// takes view.
  Future<(OcptOnSetBloc, OcptOnSetTakesBloc, List<String>, String)> buildLoaded({
    int takeCount = 0,
  }) async {
    clock = DateTime.utc(2099, 3, 1, 9);
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
    }
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetTakesBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      now: () => clock,
    );
    addTearDown(bloc.close);

    return (modeBloc, bloc, shotIds, dayId);
  }

  /// Wait for the mode to hold [count] takes of the shot [shotId].
  Future<OcptOnSetState> waitForTakes(OcptOnSetBloc modeBloc, String shotId, int count) =>
      waitFor<OcptOnSetState>(modeBloc, (state) => state.takesOf(shotId).length == count);

  test("a take is created on the shot being shot, number after number", () async {
    final (modeBloc, bloc, shotIds, dayId) = await buildLoaded();

    // The second tap is made once the first take shows: two taps on the very same ready take are
    // one gesture on one take.
    bloc.add(const OcptOnSetTakeAddedEvent());
    await waitForTakes(modeBloc, shotIds.first, 1);
    bloc.add(const OcptOnSetTakeAddedEvent());
    final state = await waitForTakes(modeBloc, shotIds.first, 2);

    expect([for (final take in state.takesOf(shotIds.first)) take.takeNumber], [1, 2]);
    expect(state.takesOf(shotIds.first).first.shootingDayId, dayId);
    expect(state.takesOf(shotIds.last), isEmpty);
  });

  test("nothing is created while no shot is being shot", () async {
    final shotIds = await harness.seedShots(1);
    await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetTakesBloc(modeBloc: modeBloc, projectsManager: harness.projectsManager);
    addTearDown(bloc.close);

    bloc.add(const OcptOnSetTakeAddedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(await harness.readTakes(), isEmpty);
  });

  test("the number asked for goes up only, and is used up by the next take", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 2);

    // Not above the next number (3): ignored.
    bloc.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 2));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(bloc.state.skipToNumber, isNull);

    bloc.add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 9));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.skipToNumber == 9);

    bloc.add(const OcptOnSetTakeAddedEvent());
    await waitForTakes(modeBloc, shotIds.first, 3);
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.skipToNumber == null);

    expect([for (final take in await harness.readTakes()) take.takeNumber], [1, 2, 9]);
  });

  test("a take looked at is forgotten when the selection moves", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 3);

    bloc.add(const OcptOnSetTakeReviewedEvent(takeNumber: 2));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.reviewedTakeNumber == 2);

    modeBloc.add(OcptOnSetShotConsultedEvent(shotId: shotIds.last));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.reviewedTakeNumber == null);
  });

  test("a take looked at is forgotten when it is deleted", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 3);
    final takes = await harness.readTakes();

    bloc.add(const OcptOnSetTakeReviewedEvent(takeNumber: 3));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.reviewedTakeNumber == 3);
    bloc.add(OcptOnSetTakeDeletedEvent(takeId: takes.last.id));
    await waitForTakes(modeBloc, shotIds.first, 2);
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.reviewedTakeNumber == null);

    expect((await harness.readTakes()).length, 2);
  });

  test("the timer runs in the manager, and stopping it writes the time elapsed", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;

    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId[take.id] == clock);
    expect(harness.projectsManager.takeTimers.startedAtOf(take.id), clock);

    // A view built later over the same manager finds the take still being timed.
    final other = OcptOnSetTakesBloc(modeBloc: modeBloc, projectsManager: harness.projectsManager);
    addTearDown(other.close);
    expect(other.state.startedAtByTakeId, {take.id: clock});

    clock = clock.add(const Duration(seconds: 42));
    bloc.add(OcptOnSetTakeTimerStoppedEvent(takeId: take.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId.isEmpty);
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.durationMs == 42000,
    );

    expect(harness.projectsManager.takeTimers.snapshot, isEmpty);
    expect((await harness.readTakes()).single.durationMs, 42000);
  });

  test("a stopped take keeps its measured time until the stored take carries it", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId.isNotEmpty);

    final seen = <OcptOnSetTakesState>[];
    final subscription = bloc.stream.listen(seen.add);
    addTearDown(subscription.cancel);
    clock = clock.add(const Duration(seconds: 42));
    bloc.add(OcptOnSetTakeTimerStoppedEvent(takeId: take.id));
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.durationMs == 42000,
    );
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.stoppedDurationMsByTakeId.isEmpty);

    // The timer is gone from the very state that already carries the measured time.
    final stopped = seen.firstWhere((state) => state.startedAtByTakeId.isEmpty);
    expect(stopped.stoppedDurationMsByTakeId, {take.id: 42000});
    final unwritten = OcptTake(
      id: take.id,
      shotId: take.shotId,
      takeNumber: take.takeNumber,
      shootingDayId: take.shootingDayId,
      verdict: OcptTakeVerdict.undecided,
      isCircled: false,
      isMos: false,
      durationMs: null,
      recordedAt: clock,
    );
    expect(stopped.takeAsStopped(unwritten).durationMs, 42000);
    expect(bloc.state.takeAsStopped(unwritten).durationMs, isNull);
  });

  test("a Start right after Stop neither times the take again nor shoots the next one", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId.isNotEmpty);
    clock = clock.add(const Duration(seconds: 42));

    // The second tap lands while the duration is still being saved.
    bloc
      ..add(OcptOnSetTakeTimerStoppedEvent(takeId: take.id))
      ..add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.durationMs == 42000,
    );
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.stoppedDurationMsByTakeId.isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(harness.projectsManager.takeTimers.snapshot, isEmpty);
    expect(modeBloc.state.takesOf(shotIds.first), hasLength(1));
    expect((await harness.readTakes()).single.durationMs, 42000);
  });

  test("starting a take timed already times a new take and keeps the duration", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final first = (await harness.readTakes()).single;
    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: first.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId.isNotEmpty);
    clock = clock.add(const Duration(seconds: 42));
    bloc.add(OcptOnSetTakeTimerStoppedEvent(takeId: first.id));
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.durationMs == 42000,
    );

    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: first.id));
    final state = await waitForTakes(modeBloc, shotIds.first, 2);
    final second = state.takesOf(shotIds.first).last;
    await waitFor<OcptOnSetTakesState>(
      bloc,
      (state) => state.startedAtByTakeId.containsKey(second.id),
    );

    expect(second.takeNumber, 2);
    expect(bloc.state.startedAtByTakeId.keys, [second.id]);
    expect(state.takesOf(shotIds.first).first.durationMs, 42000);
  });

  test("starting a timed take of another shot, looked at, creates nothing", () async {
    final (modeBloc, bloc, shotIds, dayId) = await buildLoaded();
    await harness.seedTake(dayId, shotIds.last);
    final take = (await harness.readTakes()).single;
    await harness.projectsManager.onSetService
        .setTakeDuration(database: harness.database, takeId: take.id, durationMs: 42000)
        .okOrFail;
    final _ = await modeBloc.reload({OcptOnSetReloadScope.onSet});

    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(await harness.readTakes(), hasLength(1));
    expect(bloc.state.startedAtByTakeId, isEmpty);
  });

  test("closing the project forgets the takes being timed", () async {
    final (_, bloc, _, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    bloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id));
    await waitFor<OcptOnSetTakesState>(bloc, (state) => state.startedAtByTakeId.isNotEmpty);

    await harness.projectsManager.closeCurrentProject().okOrFail;

    expect(harness.projectsManager.takeTimers.snapshot, isEmpty);
    // Reopen one so the tear down has a project to close.
    await harness.setUp();
  });

  test("a verdict is given, taken back by pressing it again, and replaced", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    Future<void> press(OcptTakeVerdict verdict, OcptTakeVerdict expected) async {
      bloc.add(OcptOnSetTakeVerdictSelectedEvent(takeId: take.id, verdict: verdict));
      await waitFor<OcptOnSetState>(
        modeBloc,
        (state) => state.takesOf(shotIds.first).single.verdict == expected,
      );
    }

    await press(OcptTakeVerdict.good, OcptTakeVerdict.good);
    await press(OcptTakeVerdict.good, OcptTakeVerdict.undecided);
    await press(OcptTakeVerdict.noGood, OcptTakeVerdict.noGood);
    await press(OcptTakeVerdict.good, OcptTakeVerdict.good);
  });

  test("the partly verdict is given, taken back, and replaced by both others", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    Future<void> press(OcptTakeVerdict verdict, OcptTakeVerdict expected) async {
      bloc.add(OcptOnSetTakeVerdictSelectedEvent(takeId: take.id, verdict: verdict));
      await waitFor<OcptOnSetState>(
        modeBloc,
        (state) => state.takesOf(shotIds.first).single.verdict == expected,
      );
    }

    await press(OcptTakeVerdict.partial, OcptTakeVerdict.partial);
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.partial);
    await press(OcptTakeVerdict.partial, OcptTakeVerdict.undecided);
    await press(OcptTakeVerdict.partial, OcptTakeVerdict.partial);
    await press(OcptTakeVerdict.good, OcptTakeVerdict.good);
    await press(OcptTakeVerdict.partial, OcptTakeVerdict.partial);
    await press(OcptTakeVerdict.noGood, OcptTakeVerdict.noGood);
  });

  test("circling is toggled, and the take keeps its other marks", () async {
    final (modeBloc, bloc, shotIds, _) = await buildLoaded(takeCount: 1);
    final take = (await harness.readTakes()).single;
    bloc.add(OcptOnSetTakeVerdictSelectedEvent(takeId: take.id, verdict: OcptTakeVerdict.good));
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.verdict == OcptTakeVerdict.good,
    );

    bloc.add(OcptOnSetTakeCircledToggledEvent(takeId: take.id));
    await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => state.takesOf(shotIds.first).single.isCircled,
    );
    bloc.add(OcptOnSetTakeCircledToggledEvent(takeId: take.id));
    final state = await waitFor<OcptOnSetState>(
      modeBloc,
      (state) => !state.takesOf(shotIds.first).single.isCircled,
    );

    expect(state.takesOf(shotIds.first).single.verdict, OcptTakeVerdict.good);
  });
}
