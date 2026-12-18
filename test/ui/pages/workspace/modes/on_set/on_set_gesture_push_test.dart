// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';

import 'on_set_scenarios_test_doubles.dart';

/// A sync manager that counts the pushes it was asked for instead of running any session.
class _CountingSyncManager extends OcptSyncManager {
  /// How many pushes were asked for.
  int pushCount = 0;

  /// Class constructor
  _CountingSyncManager()
    : super(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );

  /// Count the push.
  @override
  Future<void> pushLocalEditsNow() async {
    pushCount++;
  }
}

/// Run the tests of what the gestures of the on-set mode do about the sync: a gesture that wrote
/// pushes at once, anything else does not.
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

  /// Let the blocs settle, which has no state to wait for when nothing was written.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 150));

  /// Build a loaded mode bloc following a day of two shots, with its two views over [sync].
  Future<(OcptOnSetBloc, OcptOnSetShotBloc, OcptOnSetTakesBloc, List<String>, String)> build(
    _CountingSyncManager sync,
  ) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final shotBloc = OcptOnSetShotBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      syncManager: sync,
    );
    addTearDown(shotBloc.close);
    final takesBloc = OcptOnSetTakesBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      syncManager: sync,
    );
    addTearDown(takesBloc.close);

    return (modeBloc, shotBloc, takesBloc, shotIds, dayId);
  }

  test("designating, validating, undoing and redoing a shot each push at once", () async {
    final sync = _CountingSyncManager();
    final (modeBloc, shotBloc, _, shotIds, _) = await build(sync);

    shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.liveShot?.id == shotIds.first);
    expect(sync.pushCount, 1);

    shotBloc.add(OcptOnSetShotValidatedEvent(shotId: shotIds.first));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.validatedShotCount == 1);
    expect(sync.pushCount, 2);

    shotBloc.add(OcptOnSetShotValidationUndoneEvent(shotId: shotIds.first));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.validatedShotCount == 0);
    expect(sync.pushCount, 3);

    shotBloc.add(OcptOnSetShotRedoRequestedEvent(shotId: shotIds.first));
    await settle();
    expect(sync.pushCount, 4);
  });

  test("a take is created, judged, circled, timed and deleted with a push each", () async {
    final sync = _CountingSyncManager();
    final (modeBloc, shotBloc, takesBloc, shotIds, _) = await build(sync);
    shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.liveShot?.id == shotIds.first);
    final designationPushes = sync.pushCount;

    takesBloc.add(const OcptOnSetTakeAddedEvent());
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.takesOf(shotIds.first).isNotEmpty);
    final takeId = modeBloc.state.takesOf(shotIds.first).single.id;
    expect(sync.pushCount - designationPushes, 1);

    takesBloc.add(OcptOnSetTakeVerdictSelectedEvent(takeId: takeId, verdict: OcptTakeVerdict.good));
    await settle();
    expect(sync.pushCount - designationPushes, 2);

    takesBloc.add(OcptOnSetTakeCircledToggledEvent(takeId: takeId));
    await settle();
    expect(sync.pushCount - designationPushes, 3);

    takesBloc.add(OcptOnSetTakeTimerStartedEvent(takeId: takeId));
    await settle();
    expect(sync.pushCount - designationPushes, 3, reason: 'starting a timer writes nothing');

    takesBloc.add(OcptOnSetTakeTimerStoppedEvent(takeId: takeId));
    await settle();
    expect(sync.pushCount - designationPushes, 4);

    takesBloc.add(OcptOnSetTakeDeletedEvent(takeId: takeId));
    await settle();
    expect(sync.pushCount - designationPushes, 5);
  });

  test("what writes nothing pushes nothing", () async {
    final sync = _CountingSyncManager();
    final (modeBloc, shotBloc, takesBloc, shotIds, _) = await build(sync);

    // No shot is being shot: nothing is created.
    takesBloc.add(const OcptOnSetTakeAddedEvent());
    shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.liveShot?.id == shotIds.first);
    final pushes = sync.pushCount;

    takesBloc
      ..add(const OcptOnSetTakeSkipRequestedEvent(takeNumber: 7))
      ..add(const OcptOnSetTakeReviewedEvent(takeNumber: 1))
      ..add(const OcptOnSetTakesWriteErrorDismissedEvent());
    await settle();

    expect(await harness.readTakes(), isEmpty);
    expect(sync.pushCount, pushes);
  });
}
