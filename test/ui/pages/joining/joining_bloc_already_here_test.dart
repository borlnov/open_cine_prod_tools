// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';
import 'package:path/path.dart' as p;

import 'joining_bloc_test_doubles.dart';

/// Run the tests of [OcptJoiningBloc] on a project already on this device.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final h = JoiningBlocHarness()..register();

  group("a project already on this device", () {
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

    test("stops the join to ask, with no failure", () async {
      final manager =
          FakeSyncManager(pairingService: h.pairingService, joinResultPath: h.joinedProjectPath)
            ..existingProjectPath = h.joinedProjectPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());

      await submitAndWait(bloc);

      expect(bloc.state.existingProjectPath, h.joinedProjectPath);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.joinFailure, isNull);
      expect(manager.joinCallCount, 1);
    });

    test("is paired with the invite and opened, straight into the workspace", () async {
      final manager =
          FakeSyncManager(pairingService: h.pairingService, joinResultPath: h.joinedProjectPath)
            ..existingProjectPath = h.joinedProjectPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final routerManager = RecordingRouterManager();
      final bloc = h.buildBloc(manager: manager, routerManager: routerManager);
      await submitAndWait(bloc);

      bloc.add(const OcptJoiningOpenExistingRequestedEvent());
      await pumpEventQueue();

      expect(manager.pairedExistingPaths, [h.joinedProjectPath]);
      expect(h.projectsManager.currentProject?.path, h.joinedProjectPath);
      expect(routerManager.replacedRoute, OcptRoute.workspace);
      expect(bloc.state.existingProjectPath, isNull);
      expect(bloc.state.isJoining, isFalse);
      expect(manager.joinCallCount, 1);
    });

    test("is deleted and joined again once the replacement is confirmed", () async {
      final existingFolder = Directory(p.join(h.tempDir.path, "Shared Movie"))..createSync();
      final existingPath = p.join(existingFolder.path, "Shared Movie.ocpt");
      File(existingPath).writeAsStringSync("the copy on this device");
      final manager =
          FakeSyncManager(pairingService: h.pairingService, joinResultPath: h.joinedProjectPath)
            ..existingProjectPath = existingPath
            ..answers.addAll([OcptSyncFlowStatus.alreadyHere, OcptSyncFlowStatus.ok]);
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());
      await submitAndWait(bloc);
      expect(existingFolder.existsSync(), isTrue);

      bloc.add(const OcptJoiningReplaceConfirmedEvent(destinationConfirmButtonText: "Join here"));
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(existingFolder.existsSync(), isFalse);
      expect(manager.joinCallCount, 2);
      expect(bloc.state.existingProjectPath, isNull);
    });

    test("is left alone when the question is closed", () async {
      final existingFolder = Directory(p.join(h.tempDir.path, "Shared Movie"))..createSync();
      final existingPath = p.join(existingFolder.path, "Shared Movie.ocpt");
      File(existingPath).writeAsStringSync("the copy on this device");
      final manager =
          FakeSyncManager(pairingService: h.pairingService, joinResultPath: h.joinedProjectPath)
            ..existingProjectPath = existingPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final bloc = h.buildBloc(manager: manager, routerManager: RecordingRouterManager());
      await submitAndWait(bloc);

      bloc.add(const OcptJoiningFailureClosedEvent());
      await pumpEventQueue();

      expect(bloc.state.existingProjectPath, isNull);
      expect(existingFolder.existsSync(), isTrue);
      expect(manager.pairedExistingPaths, isEmpty);
    });
  });
}
