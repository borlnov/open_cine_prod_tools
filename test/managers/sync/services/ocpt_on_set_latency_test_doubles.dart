// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Two paired devices of one project syncing through a real relay served on the loopback
/// interface: what the latency of an on-set gesture is measured on.
///
/// Each device runs a real sync session over a real transport (HTTP for the pushes and the pulls,
/// a WebSocket for the pings), against the real relay server and its SQLite store; only the network
/// between them is the loopback one.
class OcptOnSetLatencyRig {
  /// The id of the project the devices share.
  static const projectId = 'project-1';

  /// The id of the shooting day the gestures are about.
  static const dayId = 'day-1';

  /// The id of the first shot of the day.
  static const firstShotId = 'shot-1';

  /// The id of the second shot of the day.
  static const secondShotId = 'shot-2';

  /// The device making the gestures.
  final OcptSyncReplica sender;

  /// The device that has to follow them.
  final OcptSyncReplica receiver;

  /// The session of [sender].
  final OcptSyncSession senderSession;

  /// The session of [receiver].
  final OcptSyncSession receiverSession;

  /// The service [sender] writes the gestures through.
  final OcptOnSetService senderService;

  /// The transports of the two devices, closed with the rig.
  final List<OcptRelayRemoteStorage> storages;

  /// The relay's HTTP server.
  final HttpServer http;

  /// The relay's store.
  final OcptRelayStore store;

  /// The folder holding the second device's file.
  final Directory directory;

  /// The `HttpOverrides` `flutter test` installed, put back when the rig closes.
  final HttpOverrides? previousOverrides;

  /// Class constructor
  OcptOnSetLatencyRig._({
    required this.sender,
    required this.receiver,
    required this.senderSession,
    required this.receiverSession,
    required this.senderService,
    required this.storages,
    required this.http,
    required this.store,
    required this.directory,
    required this.previousOverrides,
  });

  /// Designate [shotId] on the sender, and measure how long the receiver takes to apply it,
  /// pushing at once when [isPushedAtOnce] and leaving it to the session's debounce otherwise.
  Future<Duration> measureDesignation(String shotId, {required bool isPushedAtOnce}) async {
    final applied = receiverSession.appliedChangesStream.firstWhere(
      (changes) => changes.tableNames.contains('active_shots'),
    );

    final watch = Stopwatch()..start();
    await senderService
        .setActiveShot(database: sender.database, dayId: dayId, shotId: shotId)
        .okOrFail;
    if (isPushedAtOnce) {
      unawaited(senderSession.pushLocalEditsNow());
    }
    await applied.timeout(const Duration(seconds: 15));
    watch.stop();

    return watch.elapsed;
  }

  /// Create a take of [shotId] on the sender, and measure how long the receiver takes to apply it.
  Future<Duration> measureTake(String shotId, {required bool isPushedAtOnce}) async {
    final applied = receiverSession.appliedChangesStream.firstWhere(
      (changes) => changes.tableNames.contains('takes'),
    );

    final watch = Stopwatch()..start();
    await senderService
        .createTake(database: sender.database, shotId: shotId, shootingDayId: dayId)
        .valueOrFail;
    if (isPushedAtOnce) {
      unawaited(senderSession.pushLocalEditsNow());
    }
    await applied.timeout(const Duration(seconds: 15));
    watch.stop();

    return watch.elapsed;
  }

  /// Start a relay and two devices syncing through it, with the given push delays.
  ///
  /// [localEditPushDelay] and [localEditPushMaxWait] are the session's own debounce: the default
  /// ones are what a gesture waits for when nothing pushes it.
  static Future<OcptOnSetLatencyRig> start({
    Duration localEditPushDelay = ocptDefaultLocalEditPushDelay,
    Duration localEditPushMaxWait = ocptDefaultLocalEditPushMaxWait,
  }) async {
    // `flutter test` installs a global HttpOverrides that fails every real request.
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;

    final directory = await Directory.systemTemp.createTemp('ocpt_on_set_latency_');
    final store = OcptRelayStore(':memory:');
    final server = OcptRelayServer(store: store, enrolmentSecret: 'enrolment-secret');
    final http = await shelf_io.serve(server.handler, 'localhost', 0);
    final relayUri = Uri.parse('http://localhost:${http.port}');

    OcptRelayRemoteStorage storageOf({String? enrolmentSecret}) => OcptRelayRemoteStorage(
      logger: const SilentLogger(),
      relayBaseUri: relayUri,
      projectId: projectId,
      token: 'token-1',
      enrolmentSecret: enrolmentSecret,
    );
    final senderStorage = storageOf(enrolmentSecret: 'enrolment-secret');
    final receiverStorage = storageOf();

    final sender = await OcptSyncReplica.first('device-sender');
    await sender.insertShot(firstShotId);
    await sender.insertShot(secondShotId);
    await sender.insertDay(dayId);
    await sender.sync(senderStorage);
    final receiver = await sender.copyTo(
      'device-receiver',
      File('${directory.path}/receiver.ocpt'),
    );
    await receiver.sync(receiverStorage);

    OcptSyncSession sessionOf(OcptSyncReplica replica, OcptRelayRemoteStorage storage) =>
        OcptSyncSession(
          logger: const SilentLogger(),
          projectId: projectId,
          database: replica.database,
          deviceId: replica.deviceId,
          relayId: 'relay-1',
          storage: storage,
          changesetService: replica.changesetService,
          pushInterval: const Duration(hours: 1),
          localEditPushDelay: localEditPushDelay,
          localEditPushMaxWait: localEditPushMaxWait,
        );
    final senderSession = sessionOf(sender, senderStorage);
    final receiverSession = sessionOf(receiver, receiverStorage);
    await senderSession.start();
    await receiverSession.start();
    // The events socket connects once something listens to it, which `start` just did.
    await Future<void>.delayed(const Duration(milliseconds: 500));

    return OcptOnSetLatencyRig._(
      sender: sender,
      receiver: receiver,
      senderSession: senderSession,
      receiverSession: receiverSession,
      senderService: OcptOnSetService(
        logger: const SilentLogger(),
        deviceId: () async => sender.deviceId,
      ),
      storages: [senderStorage, receiverStorage],
      http: http,
      store: store,
      directory: directory,
      previousOverrides: previousOverrides,
    );
  }

  /// Stop the sessions and the transports, shut the relay and remove the files.
  Future<void> close() async {
    await senderSession.stop();
    await receiverSession.stop();
    for (final storage in storages) {
      storage.dispose();
    }
    await http.close(force: true);
    store.close();
    await sender.close();
    await receiver.close();
    await directory.delete(recursive: true);
    HttpOverrides.global = previousOverrides;
  }
}
