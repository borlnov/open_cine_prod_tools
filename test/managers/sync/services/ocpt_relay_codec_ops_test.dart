// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';

/// Run the tests of the bodies large enough to be handled in an isolate.
void main() {
  group('large bodies', () {
    test('a long log and a large copy are read and sent as short ones are', () async {
      final payload = Uint8List(400 * 1024)..fillRange(0, 400 * 1024, 7);
      final descriptor = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-1',
        sequenceUpTo: const OcptSequenceNumber(3),
        byteLength: payload.length,
        contentDigest: 'digest',
      );
      final sent = <String>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        projectId: 'project-1',
        token: 'token',
        httpClient: MockClient((request) async {
          if (request.method == 'POST') {
            sent.add(request.body);
            return http.Response('', 204);
          }
          return http.Response(
            request.url.path.endsWith('snapshot')
                ? jsonEncode({'descriptor': descriptor.toJson(), 'bytes': base64Encode(payload)})
                : jsonEncode([
                    OcptStoredChangeset(
                      sequenceNumber: const OcptSequenceNumber(1),
                      envelope: OcptChangesetEnvelope(
                        changesetId: 'changeset-1',
                        originDeviceId: 'device-a',
                        lamport: 1,
                        createdAt: DateTime.utc(2026),
                        payload: payload,
                      ),
                    ).toJson(),
                  ]),
            200,
          );
        }),
      );

      final log = await storage.readSince(OcptSequenceNumber.zero);
      final copy = await storage.fetchLatestSnapshot();
      await storage.uploadSnapshot(descriptor, payload);

      expect(log.value!.single.envelope.payload, payload);
      expect(copy.value!.$2, payload);
      expect(jsonDecode(sent.single), {
        'descriptor': descriptor.toJson(),
        'bytes': base64Encode(payload),
      });
    });
  });
}
