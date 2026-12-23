// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_failure.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';
import 'package:path/path.dart' as p;

import 'joining_bloc_test_doubles.dart';

/// Run the tests of [OcptJoiningBloc]: the join steps and a failed join.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final h = JoiningBlocHarness()..register();

  test(
    "a valid manual entry emits the join steps in order then succeeds, without navigating",
    () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      );
      final routerManager = RecordingRouterManager();
      final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

      final steps = <OcptJoinStep?>[];
      final subscription = bloc.stream.listen((state) => steps.add(state.joinStep));

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: h.validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();
      await subscription.cancel();

      expect(steps, [
        OcptJoinStep.connecting,
        OcptJoinStep.downloading,
        OcptJoinStep.opening,
        null,
      ]);
      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.joinSucceeded, isTrue);
      // The bloc never navigates on its own once a join succeeds: only
      // `OcptJoiningOpenRequestedEvent` does, on the user's own explicit "Ouvrir".
      expect(routerManager.pushedRoute, isNull);
      expect(routerManager.replacedRoute, isNull);
      expect(h.projectsManager.currentProject?.path, h.joinedProjectPath);
    },
  );

  test("the page's start reports whether the secure storage is available", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

    bloc.add(const OcptJoiningStartedEvent());
    await pumpEventQueue();
    expect(bloc.state.isSecureStorageAvailable, isTrue);

    manager.secureStorageAvailable = false;
    final otherBloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());
    otherBloc.add(const OcptJoiningStartedEvent());
    await pumpEventQueue();
    expect(otherBloc.state.isSecureStorageAvailable, isFalse);
  });

  test("the page's start notices a secure storage that does not answer", () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      secureStorageChannel,
      (call) async => throw const FormatException('Unexpected extension byte'),
    );
    addTearDown(() => mockSecureStorage(h.secureStore));
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

    bloc.add(const OcptJoiningStartedEvent());
    await pumpEventQueue();

    expect(bloc.state.isSecureStorageAvailable, isFalse);
  });

  for (final (failure, reason) in [
    (OcptSyncFlowStatus.emptyRelay, OcptJoinFailure.emptyRelay),
    (OcptSyncFlowStatus.rejected, OcptJoinFailure.rejected),
    (OcptSyncFlowStatus.unreachable, OcptJoinFailure.unreachable),
    (OcptSyncFlowStatus.snapshotFailed, OcptJoinFailure.snapshotUnreadable),
    (OcptSyncFlowStatus.secureStorageUnavailable, OcptJoinFailure.secureStorageUnavailable),
  ]) {
    test("a join the relay answers with ${failure.name} surfaces the join error", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..failWith = failure;
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: h.validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isTrue);
      expect(bloc.state.joinFailure, reason);
      expect(bloc.state.joinSucceeded, isFalse);
      expect(h.projectsManager.currentProject, isNull);
    });
  }

  group("a failed join", () {
    /// Submit [h.validInviteLink] to [bloc] as a manual entry, and wait for the answer.
    Future<void> submitAndWait(OcptJoiningBloc bloc) async {
      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: h.validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();
    }

    test("keeps the invite and is joined again on request", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..answers.add(OcptSyncFlowStatus.rejected);
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      await submitAndWait(bloc);
      expect(bloc.state.joinFailure, OcptJoinFailure.rejected);
      expect(bloc.state.invite?.projectId, "project-abc");

      bloc.add(const OcptJoiningRetryRequestedEvent(destinationConfirmButtonText: "Join here"));
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
      expect(bloc.state.joinFailure, isNull);
      expect(h.projectsManager.currentProject?.path, h.joinedProjectPath);
    });

    test("says the project could not be opened when the retrieved file cannot be", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: p.join(h.tempDir.path, "missing.ocpt"),
      );
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      await submitAndWait(bloc);

      expect(bloc.state.joinFailure, OcptJoinFailure.openFailed);
      expect(bloc.state.joinSucceeded, isFalse);
    });

    test("is forgotten, with its invite, when the failure is closed", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.emptyRelay;
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      await submitAndWait(bloc);
      expect(bloc.state.joinFailure, isNotNull);

      bloc.add(const OcptJoiningFailureClosedEvent());
      await pumpEventQueue();

      expect(bloc.state.joinFailure, isNull);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.invite, isNull);

      bloc.add(const OcptJoiningRetryRequestedEvent(destinationConfirmButtonText: "Join here"));
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);
    });

    test("is not a join failure when the text is not an invite at all", () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      );
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      bloc.add(
        const OcptJoiningManualSubmittedEvent(
          inviteLinkText: "nonsense",
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(bloc.state.joinFailed, isTrue);
      expect(bloc.state.joinFailure, isNull);
    });
  });
}
