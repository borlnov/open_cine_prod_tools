// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetBloc] and [OcptOnSetShotBloc], event by event.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Build the mode bloc, wired to the test project.
  OcptOnSetBloc buildBloc() => OcptOnSetBloc(
    projectsManager: harness.projectsManager,
    propertiesManager: harness.propertiesManager,
    routerManager: harness.routerManager,
  );

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<OcptOnSetState> waitFor(
    OcptOnSetBloc bloc,
    bool Function(OcptOnSetState) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Build a mode bloc and its shot view, loaded.
  Future<(OcptOnSetBloc, OcptOnSetShotBloc)> buildLoaded() async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    await waitFor(bloc, (state) => !state.isLoading);
    final shotBloc = OcptOnSetShotBloc(modeBloc: bloc, projectsManager: harness.projectsManager);
    addTearDown(shotBloc.close);

    return (bloc, shotBloc);
  }

  group("loading", () {
    test("a project with no day opens on no day and the stored text size", () async {
      await harness.propertiesManager.onSetTextSize.store(OcptOnSetTextSize.large);

      final bloc = buildBloc();
      addTearDown(bloc.close);
      final state = await waitFor(bloc, (state) => !state.isLoading);

      expect(state.selectedDayId, isNull);
      expect(state.days, isEmpty);
      expect(state.textSize, OcptOnSetTextSize.large);
      expect(state.title, "My Movie");
    });

    test("it opens on the next day to come, with its lines in schedule order", () async {
      final shotIds = await harness.seedShots(2);
      await harness.seedDayWithShots(DateTime(2001), shotIds);
      final nextDayId = await harness.seedDayWithShots(DateTime(2099), shotIds.reversed.toList());

      final bloc = buildBloc();
      addTearDown(bloc.close);
      final state = await waitFor(bloc, (state) => !state.isLoading);

      expect(state.selectedDayId, nextDayId);
      expect(state.dayShots.map((shot) => shot.id), shotIds.reversed);
      expect(state.liveShot, isNull);
      expect(state.validatedShotCount, 0);
    });
  });

  group("the mode events", () {
    test("a panel is toggled open, toggled shut, and closed", () async {
      final (bloc, _) = await buildLoaded();

      bloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.day));
      expect((await waitFor(bloc, (s) => s.panel == OcptOnSetPanel.day)).panel, OcptOnSetPanel.day);
      bloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.day));
      await waitFor(bloc, (s) => s.panel == OcptOnSetPanel.none);
      bloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp));
      await waitFor(bloc, (s) => s.panel == OcptOnSetPanel.nextUp);
      bloc.add(const OcptOnSetPanelClosedEvent());
      await waitFor(bloc, (s) => s.panel == OcptOnSetPanel.none);
    });

    test("a day is followed, and an unknown day is ignored", () async {
      final shotIds = await harness.seedShots(1);
      final first = await harness.seedDayWithShots(DateTime(2099), shotIds);
      final second = await harness.seedDayWithShots(DateTime(2099, 1, 2), shotIds);
      final (bloc, _) = await buildLoaded();
      expect(bloc.state.selectedDayId, first);

      bloc.add(const OcptOnSetDaySelectedEvent(dayId: "no-such-day"));
      bloc.add(OcptOnSetDaySelectedEvent(dayId: second));
      await waitFor(bloc, (s) => s.selectedDayId == second);

      expect(bloc.state.selectedDayId, second);
    });

    test("a reload of the plan keeps the day followed, not the day to come", () async {
      final shotIds = await harness.seedShots(1);
      await harness.seedDayWithShots(DateTime(2099), shotIds);
      final second = await harness.seedDayWithShots(DateTime(2099, 1, 2), shotIds);
      final (bloc, _) = await buildLoaded();
      bloc.add(OcptOnSetDaySelectedEvent(dayId: second));
      await waitFor(bloc, (s) => s.selectedDayId == second);

      expect(await bloc.reload(const {OcptOnSetReloadScope.plan}), isTrue);

      expect(bloc.state.selectedDayId, second);
    });

    test("a shot is consulted, and the live shot restored", () async {
      final shotIds = await harness.seedShots(2);
      await harness.seedDayWithShots(DateTime(2099), shotIds);
      final (bloc, shotBloc) = await buildLoaded();
      shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => s.liveShot?.id == shotIds.first);

      bloc.add(OcptOnSetShotConsultedEvent(shotId: shotIds.last));
      await waitFor(bloc, (s) => s.isConsulting);
      expect(bloc.state.shownShot!.id, shotIds.last);
      expect(bloc.state.liveShot!.id, shotIds.first);

      // Consulting the live shot is going back to it.
      bloc.add(OcptOnSetShotConsultedEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => !s.isConsulting);
      bloc.add(OcptOnSetShotConsultedEvent(shotId: shotIds.last));
      await waitFor(bloc, (s) => s.isConsulting);
      await bloc.addAndWait(const OcptOnSetLiveRestoredEvent());
      expect(bloc.state.isConsulting, isFalse);
      expect(bloc.state.shownShot!.id, shotIds.first);
    });

    test("the text size is stored and applied", () async {
      final (bloc, _) = await buildLoaded();

      bloc.add(const OcptOnSetTextSizeSelectedEvent(textSize: OcptOnSetTextSize.extraLarge));
      await waitFor(bloc, (s) => s.textSize == OcptOnSetTextSize.extraLarge);

      expect(
        await harness.propertiesManager.onSetTextSize.loadOrNull(),
        OcptOnSetTextSize.extraLarge,
      );
    });

    test("going back closes the project and leaves through the router", () async {
      final (bloc, _) = await buildLoaded();

      bloc.add(const OcptOnSetBackRequestedEvent());
      for (var i = 0; i < 100 && harness.routerManager.popCount == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(harness.routerManager.popCount, 1);
      expect(harness.projectsManager.currentProject, isNull);
      // Reopen one so the tear down has a project to close.
      await harness.setUp();
    });
  });

  group("the shot events", () {
    test("a designation is written, shown, and survives a reload", () async {
      final shotIds = await harness.seedShots(2);
      final dayId = await harness.seedDayWithShots(DateTime(2099), shotIds);
      final (bloc, shotBloc) = await buildLoaded();

      shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.last));
      await waitFor(bloc, (s) => s.liveShot?.id == shotIds.last);

      expect((await harness.readActiveShots())[dayId]!.shotId, shotIds.last);
      expect(await bloc.reload(OcptOnSetReloadScope.values.toSet()), isTrue);
      expect(bloc.state.liveShot!.id, shotIds.last);
    });

    test("a shot is validated, the validation undone, and the shot redone", () async {
      final shotIds = await harness.seedShots(1);
      await harness.seedDayWithShots(DateTime(2099), shotIds);
      final (bloc, shotBloc) = await buildLoaded();
      shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => s.liveShot != null);

      shotBloc.add(OcptOnSetShotValidatedEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => s.validatedShotCount == 1);
      expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.shot);

      shotBloc.add(OcptOnSetShotValidationUndoneEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => s.validatedShotCount == 0);
      expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.toShoot);

      shotBloc.add(OcptOnSetShotRedoRequestedEvent(shotId: shotIds.first));
      await waitFor(bloc, (s) => s.liveShot?.status == OcptShotStatus.retake);
      expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.retake);
    });

    test(
      "nothing is designated while no day is followed, and a write error is dismissed",
      () async {
        final shotIds = await harness.seedShots(1);
        final (bloc, shotBloc) = await buildLoaded();
        expect(bloc.state.selectedDayId, isNull);

        shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shotIds.first));
        shotBloc.add(const OcptOnSetShotWriteErrorDismissedEvent());
        await Future<void>.delayed(const Duration(milliseconds: 100));

        expect(await harness.readActiveShots(), isEmpty);
        expect(shotBloc.state.hasWriteError, isFalse);
      },
    );
  });
}
