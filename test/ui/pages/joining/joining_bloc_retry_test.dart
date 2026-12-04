// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';

import 'joining_bloc_test_doubles.dart';

/// Run the tests of [OcptJoiningBloc] on a download that cannot reach the relay.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final h = JoiningBlocHarness()..register();

  group("a download that cannot reach the relay", () {
    /// Submit [h.validInviteLink] to [bloc] as a manual entry.
    void submit(OcptJoiningBloc bloc) => bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: h.validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );

    test("is tried again after each delay, then fails once the last attempt did", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.unreachable;
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 1), Duration(milliseconds: 1), Duration.zero],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinFailed);

      expect(manager.joinCallCount, 4);
      expect(bloc.state.isRetrying, isFalse);
      expect(bloc.state.isJoining, isFalse);
    });

    test("succeeds as soon as an attempt does", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 1), Duration(milliseconds: 1)],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.isRetrying, isFalse);
    });

    test("keeps the downloading step, flagged as trying again, while it waits", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 30)],
      );
      final seen = <(OcptJoinStep?, bool)>[];
      final subscription = bloc.stream.listen(
        (state) => seen.add((state.joinStep, state.isRetrying)),
      );
      addTearDown(subscription.cancel);

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(seen, contains((OcptJoinStep.downloading, true)));
      expect(seen.where((entry) => entry.$1 == OcptJoinStep.connecting && entry.$2), isEmpty);
    });

    for (final status in [
      OcptSyncFlowStatus.rejected,
      OcptSyncFlowStatus.emptyRelay,
      OcptSyncFlowStatus.snapshotFailed,
    ]) {
      test("is not tried again for ${status.name}", () async {
        final manager = FakeSyncManager(
          pairingService: h.pairingService,
          joinResultPath: h.joinedProjectPath,
        )..failWith = status;
        final bloc = h.buildBloc(
          manager: manager,
          routerManager: RecordingRouterManager(),
          retryDelays: const [Duration.zero, Duration.zero, Duration.zero],
        );

        submit(bloc);
        await bloc.stream.firstWhere((state) => state.joinFailed);
        await pumpEventQueue();

        expect(manager.joinCallCount, 1);
      });
    }

    test("is tried again at once when the app returns to the foreground", () async {
      final lifeCycle = FakeAppLifeCycleManager();
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        lifeCycleManager: lifeCycle,
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);
      expect(bloc.state.isRetrying, isTrue);

      lifeCycle.emit(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);

      lifeCycle.emit(AppLifecycleState.resumed);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
    });

    test("is tried again at once when the app was away while it failed", () async {
      final lifeCycle = FakeAppLifeCycleManager();
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
        whileJoining: () async {
          if (lifeCycle.hasListener) {
            lifeCycle.emit(AppLifecycleState.paused);
            await pumpEventQueue();
            lifeCycle.emit(AppLifecycleState.resumed);
            await pumpEventQueue();
          }
        },
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        lifeCycleManager: lifeCycle,
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
    });

    test("stops being tried again when the user cancels", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.unreachable;
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: RecordingRouterManager(),
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await pumpEventQueue();
      expect(bloc.state.isRetrying, isTrue);

      bloc.add(const OcptJoiningCancelledEvent());
      await pumpEventQueue();

      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.isRetrying, isFalse);
      expect(bloc.state.joinFailed, isFalse);
    });
  });
}
