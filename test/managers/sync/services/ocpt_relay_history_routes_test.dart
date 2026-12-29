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
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

/// Get the changeset [changesetId].
OcptChangesetEnvelope _envelope(String changesetId) => OcptChangesetEnvelope(
  changesetId: changesetId,
  originDeviceId: 'device-a',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList([1]),
);

/// Run the tests of the routes of the relay's history.
void main() {
  group('the history', () {
    /// Get a storage whose every request is answered [status] with [body].
    OcptRelayRemoteStorage answering(int status, String body) => OcptRelayRemoteStorage(
      logger: const SilentLogger(),
      relayBaseUri: Uri.parse('http://relay.test'),
      projectId: 'project-1',
      token: 'token-1',
      httpClient: MockClient((request) async => http.Response(body, status)),
    );

    final changeset = OcptStoredChangeset(
      sequenceNumber: const OcptSequenceNumber(3),
      envelope: _envelope('a'),
    );

    test('a 404 with no error of ours is a relay with no such calls', () async {
      final storage = answering(404, 'Route not found');

      expect(
        (await storage.replaceChangeset(changeset, replacedDigest: 'read')).status,
        OcptRemoteStorageStatus.unsupported,
      );
      expect((await storage.readHistoryMark()).status, OcptRemoteStorageStatus.unsupported);
      expect((await storage.writeHistoryMark(null)).status, OcptRemoteStorageStatus.unsupported);
    });

    test('a server error that is not ours is a relay out of reach', () async {
      for (final status in [500, 502, 503]) {
        final storage = answering(status, '<html>Bad gateway</html>');

        expect(
          (await storage.replaceChangeset(changeset, replacedDigest: 'read')).status,
          OcptRemoteStorageStatus.unreachable,
        );
        expect((await storage.writeHistoryMark(null)).status, OcptRemoteStorageStatus.unreachable);
        expect((await storage.readHistoryMark()).status, OcptRemoteStorageStatus.unreachable);
      }
    });

    test('a 404 of ours is a refusal', () async {
      const error = OcptSyncError(code: OcptSyncErrorCode.unknownChangeset, message: 'none');
      final storage = answering(404, jsonEncode(error.toJson()));

      final replaced = await storage.replaceChangeset(changeset, replacedDigest: 'read');

      expect(replaced.status, OcptRemoteStorageStatus.rejected);
      expect(replaced.extraInfo, error);
    });

    test('a content replaced since it was read has a status of its own', () async {
      const error = OcptSyncError(
        code: OcptSyncErrorCode.changesetContentMismatch,
        message: 'replaced',
      );
      final storage = answering(409, jsonEncode(error.toJson()));

      expect(
        (await storage.replaceChangeset(changeset, replacedDigest: 'read')).status,
        OcptRemoteStorageStatus.outdated,
      );
    });

    test('the mark is read, and written to the changeset and mark routes', () async {
      final requests = <http.Request>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('http://relay.test'),
        projectId: 'project-1',
        token: 'token-1',
        httpClient: MockClient((request) async {
          requests.add(request);
          return request.method == 'GET'
              ? http.Response(jsonEncode(const OcptHistoryMark('held').toJson()), 200)
              : http.Response('', 204);
        }),
      );

      expect((await storage.readHistoryMark()).value, 'held');
      expect((await storage.writeHistoryMark('next')).status, OcptRemoteStorageStatus.ok);
      expect(
        (await storage.replaceChangeset(changeset, replacedDigest: 'read')).status,
        OcptRemoteStorageStatus.ok,
      );
      expect(requests.map((request) => '${request.method} ${request.url.path}'), [
        'GET /projects/project-1/history-mark',
        'PUT /projects/project-1/history-mark',
        'PUT /projects/project-1/changesets/3',
      ]);
    });
  });
}
