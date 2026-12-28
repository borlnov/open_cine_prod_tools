// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

/// The bearer token of the project the tests create.
const _token = 'token-1';

/// The time a test waits before it gives up.
const _timeout = Timeout(Duration(seconds: 5));

/// Get the blob id of [bytes]: their SHA-256 digest.
String _idOf(List<int> bytes) => sha256.convert(bytes).toString();

/// Wrap [inner] as a relay older than blobs: its router knows nothing under `/blobs` and answers
/// the plain `404` a route-less shelf router sends.
shelf.Handler _oldRelay(shelf.Handler inner) => (request) {
  if (request.url.path.contains('/blobs')) {
    return shelf.Response.notFound('Route not found');
  }

  return inner(request);
};

/// Run the blob tests of [OcptRelayUpstreamClient].
void main() {
  group('OcptRelayUpstreamClient blobs', () {
    late OcptRelayStore store;
    late HttpServer httpServer;
    late HttpServer oldHttpServer;
    late OcptRelayUpstreamClient client;
    late OcptRelayUpstreamClient oldClient;

    setUp(() async {
      store = OcptRelayStore(':memory:', maxBlobBytes: 16, blobQuotaBytes: 20);
      store.createProject(
        projectId: 'project-1',
        tokenHash: sha256.convert(utf8.encode(_token)).toString(),
      );
      final server = OcptRelayServer(store: store, enrolmentSecret: 'secret');
      httpServer = await shelf_io.serve(server.handler, 'localhost', 0);
      oldHttpServer = await shelf_io.serve(_oldRelay(server.handler), 'localhost', 0);
      client = OcptRelayUpstreamClient(
        baseUri: Uri.parse('http://localhost:${httpServer.port}'),
        token: _token,
      );
      oldClient = OcptRelayUpstreamClient(
        baseUri: Uri.parse('http://localhost:${oldHttpServer.port}'),
        token: _token,
      );
    });

    tearDown(() async {
      client.close();
      oldClient.close();
      await httpServer.close(force: true);
      await oldHttpServer.close(force: true);
      store.close();
    });

    test('a blob put is held, listed and read back', () async {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final id = _idOf(bytes);

      final put = await client.putBlob('project-1', id, bytes);
      final has = await client.hasBlob('project-1', id);
      final list = await client.listBlobs('project-1');
      final get = await client.getBlob('project-1', id);

      expect(put, OcptRelayBlobStatus.ok);
      expect(has, OcptRelayBlobStatus.ok);
      expect(list.status, OcptRelayBlobStatus.ok);
      expect(list.blobIds, [id]);
      expect(get.status, OcptRelayBlobStatus.ok);
      expect(get.bytes, bytes);
    }, timeout: _timeout);

    test('a blob the relay does not hold is unknownBlob, not unsupported', () async {
      final id = _idOf([9]);

      final has = await client.hasBlob('project-1', id);
      final get = await client.getBlob('project-1', id);

      expect(has, OcptRelayBlobStatus.unknownBlob);
      expect(get.status, OcptRelayBlobStatus.unknownBlob);
      expect(get.bytes, isNull);
    }, timeout: _timeout);

    test('an oversize and an over-quota upload are reported as statuses', () async {
      final tooLarge = Uint8List.fromList(List.filled(17, 1));
      final first = Uint8List.fromList(List.filled(16, 2));
      final second = Uint8List.fromList(List.filled(8, 3));
      await client.putBlob('project-1', _idOf(first), first);

      expect(
        await client.putBlob('project-1', _idOf(tooLarge), tooLarge),
        OcptRelayBlobStatus.payloadTooLarge,
      );
      expect(
        await client.putBlob('project-1', _idOf(second), second),
        OcptRelayBlobStatus.quotaExceeded,
      );
    }, timeout: _timeout);

    test('an older relay is unsupported on every blob call', () async {
      final bytes = Uint8List.fromList([1]);
      final id = _idOf(bytes);

      expect(await oldClient.putBlob('project-1', id, bytes), OcptRelayBlobStatus.unsupported);
      expect(await oldClient.hasBlob('project-1', id), OcptRelayBlobStatus.unsupported);
      expect((await oldClient.getBlob('project-1', id)).status, OcptRelayBlobStatus.unsupported);
      expect((await oldClient.listBlobs('project-1')).status, OcptRelayBlobStatus.unsupported);
    }, timeout: _timeout);

    test('a refusal that is not a missing blob throws, on every blob call', () async {
      final bytes = Uint8List.fromList([1]);
      final id = _idOf(bytes);
      final wrongToken = OcptRelayUpstreamClient(baseUri: client.baseUri, token: 'wrong');
      addTearDown(wrongToken.close);
      final unknownProject = 'nobody';

      expect(() => wrongToken.putBlob('project-1', id, bytes), throwsStateError);
      expect(() => wrongToken.getBlob('project-1', id), throwsStateError);
      expect(() => wrongToken.hasBlob('project-1', id), throwsStateError);
      expect(() => wrongToken.listBlobs('project-1'), throwsStateError);
      expect(() => client.hasBlob(unknownProject, id), throwsStateError);
      expect(() => client.getBlob(unknownProject, id), throwsStateError);
      expect(() => client.listBlobs(unknownProject), throwsStateError);
    }, timeout: _timeout);

    test('a 409 that is not the relay saying deleted meanwhile is a failure', () async {
      final proxy = await shelf_io.serve(
        (request) => shelf.Response(409, body: 'Conflict'),
        'localhost',
        0,
      );
      addTearDown(() => proxy.close(force: true));
      final behindProxy = OcptRelayUpstreamClient(
        baseUri: Uri.parse('http://localhost:${proxy.port}'),
        token: _token,
      );
      addTearDown(behindProxy.close);
      final bytes = Uint8List.fromList([1]);

      expect(() => behindProxy.putBlob('project-1', _idOf(bytes), bytes), throwsStateError);
    }, timeout: _timeout);
  });
}
