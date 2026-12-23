// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';

import 'joining_bloc_test_doubles.dart';

/// Run the tests of [OcptJoiningBloc] on its invites, its cancellation and its busy state.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final h = JoiningBlocHarness()..register();

  test("a valid scanned invite joins the project just like a manual submission", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    final invite = OcptRelayInvite(
      relayBaseUri: Uri.parse(JoiningBlocHarness.relayBaseUri),
      projectId: "project-abc",
      token: "token-1",
    );
    bloc.add(
      OcptJoiningInviteScannedEvent(
        invite.toInviteString(),
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 1);
    expect(bloc.state.joinFailed, isFalse);
    expect(bloc.state.joinSucceeded, isTrue);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test("OcptJoiningOpenRequestedEvent replaces the Rejoindre screen with the workspace", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: h.validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();
    expect(bloc.state.joinSucceeded, isTrue);
    expect(routerManager.replacedRoute, isNull);

    bloc.add(const OcptJoiningOpenRequestedEvent());
    await pumpEventQueue();

    expect(routerManager.replacedRoute, OcptRoute.workspace);
    expect(routerManager.pushedRoute, isNull);
  });

  test("cancelling mid-join stops it, with no success and no navigation", () async {
    final joinGate = Completer<void>();
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
      whileJoining: () => joinGate.future,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: h.validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(bloc.state.isJoining, isTrue);
    expect(bloc.state.joinStep, OcptJoinStep.downloading);

    bloc.add(const OcptJoiningCancelledEvent());
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinStep, isNull);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(bloc.state.joinFailed, isFalse);

    // The underlying (un-cancellable) join keeps running and eventually finishes, but the bail-out
    // in `_join` means none of that is ever reported: no success, no failure, no navigation.
    joinGate.complete();
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(bloc.state.joinFailed, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test("a code scanned during a join is ignored", () async {
    final joinGate = Completer<void>();
    var joins = 0;
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
      whileJoining: () {
        joins++;
        return joinGate.future;
      },
    );
    final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

    for (final scannedText in [h.validInviteLink, "not an invite", h.validInviteLink]) {
      bloc.add(
        OcptJoiningInviteScannedEvent(scannedText, destinationConfirmButtonText: "Join here"),
      );
      await pumpEventQueue();
    }

    expect(joins, 1);
    expect(bloc.state.isJoining, isTrue);

    joinGate.complete();
    await pumpEventQueue();
    expect(bloc.state.joinSucceeded, isTrue);
  });

  test("a malformed manual entry surfaces an error without ever calling the relay", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningManualSubmittedEvent(
        inviteLinkText: "not an invite link at all",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isTrue);
    expect(routerManager.pushedRoute, isNull);
    expect(h.projectsManager.currentProject, isNull);
  });

  test("an empty manual field surfaces an error without ever calling the relay", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningManualSubmittedEvent(
        inviteLinkText: "",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.joinFailed, isTrue);
  });

  test("a bad scanned string surfaces an error without ever calling the relay", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningInviteScannedEvent(
        "this is not a QR code this app understands",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isTrue);
    expect(routerManager.pushedRoute, isNull);
  });

  test("a scanned invite whose query is not valid UTF-8 fails without throwing", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

    bloc.add(
      const OcptJoiningInviteScannedEvent(
        "ocpt://join?r=%FF&p=x&t=y",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.joinFailed, isTrue);
  });

  test("dismissing the error clears the flag", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningInviteScannedEvent("garbage", destinationConfirmButtonText: "Join here"),
    );
    await pumpEventQueue();
    expect(bloc.state.joinFailed, isTrue);

    bloc.add(const OcptJoiningErrorDismissedEvent());
    await pumpEventQueue();
    expect(bloc.state.joinFailed, isFalse);
  });

  test("the busy state is set for the whole time a join is in flight", () async {
    final joinGate = Completer<void>();
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
      whileJoining: () => joinGate.future,
    );
    final routerManager = RecordingRouterManager();
    final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: h.validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(bloc.state.isJoining, isTrue);
    expect(bloc.state.joinFailed, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);

    joinGate.complete();
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinSucceeded, isTrue);
    // Still no navigation on its own — see "OcptJoiningOpenRequestedEvent replaces..." above.
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test(
    "on mobile, resolves the destination through the projects manager's own new-projects folder, "
    "with no dialog to cancel",
    () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      );
      final routerManager = RecordingRouterManager();
      final bloc = h.buildBloc(manager: manager, routerManager: routerManager);

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: h.validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      // Nothing asks where to put the project: the join runs straight through to the fake relay,
      // into the projects manager's own new-projects folder.
      expect(manager.joinCallCount, 1);
      expect(manager.lastParentDirectoryPath, h.tempDir.path);
      expect(bloc.state.joinSucceeded, isTrue);
    },
  );

  test(
    "on desktop, the picked folder is used and labelled with the given confirm button text",
    () async {
      final manager = FakeSyncManager(
        pairingService: h.pairingService,
        joinResultPath: h.joinedProjectPath,
      );
      final routerManager = RecordingRouterManager();
      final saveLocationService = RecordingSaveLocationService(directoryAnswer: h.tempDir.path);
      final bloc = h.buildBloc(
        manager: manager,
        routerManager: routerManager,
        exportManager: FakeExportManager(isMobile: false, saveLocationService: saveLocationService),
      );

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: h.validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(saveLocationService.askCount, 1);
      expect(saveLocationService.lastConfirmButtonText, "Join here");
      expect(manager.joinCallCount, 1);
      expect(manager.lastParentDirectoryPath, h.tempDir.path);
      expect(bloc.state.joinSucceeded, isTrue);
    },
  );

  test("on desktop, cancelling the folder picker cancels the join with no error", () async {
    final manager = FakeSyncManager(
      pairingService: h.pairingService,
      joinResultPath: h.joinedProjectPath,
    );
    final routerManager = RecordingRouterManager();
    final saveLocationService = RecordingSaveLocationService();
    final bloc = h.buildBloc(
      manager: manager,
      routerManager: routerManager,
      exportManager: FakeExportManager(isMobile: false, saveLocationService: saveLocationService),
    );

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: h.validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(saveLocationService.askCount, 1);
    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isFalse);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });
}
