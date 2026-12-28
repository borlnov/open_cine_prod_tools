// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';

import 'ocpt_sync_history_erasure_test_doubles.dart';
import 'services/ocpt_field_conflict_test_doubles.dart';

/// Run the tests of a cleaning that raises.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptHistoryEnvironment environment;

  setUpAll(() async => environment = await OcptHistoryEnvironment.start());
  setUp(() => environment.open());
  tearDown(() => environment.close());

  /// Serve a relay stopped at the end of the test.
  Future<OcptHistoryRelay> relay([String name = 'one']) async {
    final served = await environment.relay(name);
    addTearDown(served.stop);
    return served;
  }

  /// Close [device] at the end of the test.
  OcptHistoryDevice owned(OcptHistoryDevice device) {
    addTearDown(device.close);
    return device;
  }

  /// Get a project shared on [server] by A, with the person, which B also holds.
  Future<(OcptHistoryDevice, OcptHistoryDevice)> shared(OcptHistoryRelay server) async {
    final a = owned(await environment.firstDevice(server));
    await a.addPerson();
    await a.sync(server);
    final b = owned(await a.copy('b'));
    return (a, b);
  }

  /// Send what [device] wrote to [server], reading nothing from it.
  Future<void> push(OcptHistoryDevice device, OcptHistoryRelay server) async {
    final pushed = await device.replica.changesetService.pushLocalEdits(
      database: device.database,
      storage: server.open(),
      relayId: server.baseUri.toString(),
      deviceId: device.replica.deviceId,
    );
    expect(pushed.status.isSuccess, isTrue);
  }

  for (final delay in [const Duration(hours: 1), Duration.zero]) {
    test('a cleaning that raises is warned of once, and waits $delay', () async {
      final server = await relay();
      final (a, _) = await shared(server);
      await a.deletePerson();
      final logger = FakeLogger();
      final service = OcptHistoryErasureService(logger: logger, retryDelay: delay);
      final probe = OcptHistoryProbeStorage(server.open())..throwing.add('readAll');

      for (var run = 0; run < 3; run++) {
        await service.clean(
          database: a.database,
          storage: probe,
          changesetService: a.replica.changesetService,
          relayId: server.baseUri.toString(),
          deviceId: a.replica.deviceId,
          publishCopy: (_, _) async => fail('nothing is published'),
          isCancelled: () => false,
        );
      }

      expect(probe.count('readAll'), delay == Duration.zero ? 3 : 1);
      final warning = logger.recordsAtLevel(LogsLevel.warn).single;
      expect(warning.message, contains('StateError'));
      expect(warning.message, isNot(contains(ocptHistoryPhone)));
      expect(warning.error, isNull);
      expect(warning.stackTrace, isNotNull);
    });
  }

  test('a changeset that cannot be cleaned does not keep the others from it', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.replica.setColumns('people', ocptHistoryPersonId, {
      'first_name': '${ocptHistoryName}2',
    });
    await push(a, server);
    await a.deletePerson();
    await push(a, server);
    final logger = FakeLogger();
    final service = OcptHistoryErasureService(logger: logger, retryDelay: const Duration(hours: 1));
    final probe = OcptHistoryProbeStorage(server.open())..throwing.add('replaceOnce');
    var published = 0;

    for (var run = 0; run < 2; run++) {
      await service.clean(
        database: a.database,
        storage: probe,
        changesetService: a.replica.changesetService,
        relayId: server.baseUri.toString(),
        deviceId: a.replica.deviceId,
        publishCopy: (sequenceUpTo, _) async {
          published++;
          const descriptor = OcptSnapshotDescriptor(
            snapshotId: 'cleaned',
            sequenceUpTo: OcptSequenceNumber(9),
            byteLength: 1,
            contentDigest: 'digest',
          );
          await server.open().uploadSnapshot(descriptor, Uint8List.fromList([1]));
          return const StatusWithExtraInfo(status: OcptSyncFlowStatus.ok, extraInfo: descriptor);
        },
        isCancelled: () => false,
      );
    }

    // The first one is left, the one after it is blanked and the copy published.
    expect(probe.count('replace'), 2);
    expect(published, 1);
    expect(server.copy?.snapshotId, 'cleaned');
    expect(server.mark, isNull);
    expect(probe.count('readAll'), 1);
    final warning = logger.recordsAtLevel(LogsLevel.warn).single;
    expect(warning.message, contains('StateError'));
    expect(warning.message, isNot(contains(ocptHistoryPhone)));
    expect(warning.error, isNull);
  });
}
