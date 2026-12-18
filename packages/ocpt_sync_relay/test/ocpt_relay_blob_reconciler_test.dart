// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

/// The enrolment secret the tests pair with.
const _enrolmentSecret = 'enrolment-secret';

/// The bearer token of the project the tests create.
const _token = 'token-1';

/// The time a test waits before it gives up.
const _timeout = Timeout(Duration(seconds: 5));

/// Get the blob id of [bytes]: their SHA-256 digest.
String _idOf(List<int> bytes) => sha256.convert(bytes).toString();

/// Build an envelope with [changesetId], from a fixed device.
OcptChangesetEnvelope _envelope(String changesetId) => OcptChangesetEnvelope(
  changesetId: changesetId,
  originDeviceId: 'device-1',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList([1, 2, 3]),
);

/// Store [bytes] as a blob of project-1 in [store] and return its id.
String _hold(OcptRelayStore store, List<int> bytes) {
  final id = _idOf(bytes);
  store.putBlob('project-1', id, Uint8List.fromList(bytes));

  return id;
}

/// Run the blob tests of [OcptRelayReconciler].
void main() {
  group('OcptRelayReconciler blobs', () {
    late OcptRelayStore upstreamStore;
    late OcptRelayStore localStore;
    late HttpServer httpServer;
    late OcptRelayUpstreamClient client;
    late OcptRelayReconciler reconciler;
    var oldRelay = false;

    setUp(() async {
      oldRelay = false;
      upstreamStore = OcptRelayStore(':memory:');
      localStore = OcptRelayStore(':memory:');
      upstreamStore.createProject(
        projectId: 'project-1',
        tokenHash: sha256.convert(utf8.encode(_token)).toString(),
      );
      final server = OcptRelayServer(store: upstreamStore, enrolmentSecret: _enrolmentSecret);
      httpServer = await shelf_io.serve(
        (request) {
          if (oldRelay && request.url.path.contains('/blobs')) {
            return shelf.Response.notFound('Route not found');
          }

          return server.handler(request);
        },
        'localhost',
        0,
      );
      client = OcptRelayUpstreamClient(
        baseUri: Uri.parse('http://localhost:${httpServer.port}'),
        token: _token,
      );
      reconciler = OcptRelayReconciler(store: localStore, upstream: client);
    });

    tearDown(() async {
      client.close();
      await httpServer.close(force: true);
      upstreamStore.close();
      localStore.close();
    });

    test('blobs are copied both ways, and a second run moves nothing', () async {
      final mine = _hold(localStore, [1, 1]);
      final theirs = _hold(upstreamStore, [2, 2]);
      final shared = _hold(localStore, [3, 3]);
      _hold(upstreamStore, [3, 3]);

      final first = await reconciler.reconcileProject(projectId: 'project-1');
      final second = await reconciler.reconcileProject(projectId: 'project-1');

      expect(first.blobsPushed, 1);
      expect(first.blobsPulled, 1);
      expect(first.blobsRefused, 0);
      expect(first.blobsSupported, isTrue);
      expect(upstreamStore.listBlobIds('project-1'), unorderedEquals([mine, theirs, shared]));
      expect(localStore.listBlobIds('project-1'), unorderedEquals([mine, theirs, shared]));
      expect(localStore.getBlob('project-1', theirs), [2, 2]);
      expect(second.blobsPushed, 0);
      expect(second.blobsPulled, 0);
    }, timeout: _timeout);

    test('changesets and blobs reconcile in the same run', () async {
      localStore.append('project-1', _envelope('set-1'));
      upstreamStore.append('project-1', _envelope('prep-1'));
      _hold(localStore, [1]);
      _hold(upstreamStore, [2]);

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect((result.pushed, result.pulled), (1, 1));
      expect((result.blobsPushed, result.blobsPulled), (1, 1));
    }, timeout: _timeout);

    test('an older upstream still reconciles changesets and is reported for blobs', () async {
      oldRelay = true;
      localStore.append('project-1', _envelope('set-1'));
      upstreamStore.append('project-1', _envelope('prep-1'));
      _hold(localStore, [1]);

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect((result.pushed, result.pulled), (1, 1));
      expect(result.blobsSupported, isFalse);
      expect((result.blobsPushed, result.blobsPulled), (0, 0));
      expect(
        localStore
            .readSince('project-1', OcptSequenceNumber.zero)
            .map((c) => c.envelope.changesetId),
        containsAll(['set-1', 'prep-1']),
      );
      expect(upstreamStore.listBlobIds('project-1'), isEmpty);
    }, timeout: _timeout);

    test('a blob a side refuses is counted and does not stop the others', () async {
      final tight = OcptRelayStore(':memory:', maxBlobBytes: 4, blobQuotaBytes: 100);
      addTearDown(tight.close);
      final tightReconciler = OcptRelayReconciler(store: tight, upstream: client);
      final small = _hold(upstreamStore, [1, 2]);
      _hold(upstreamStore, [1, 2, 3, 4, 5, 6]);

      final result = await tightReconciler.reconcileProject(projectId: 'project-1');

      expect(result.blobsPulled, 1);
      expect(result.blobsRefused, 1);
      expect(tight.listBlobIds('project-1'), [small]);
    }, timeout: _timeout);

    test('an upstream that refuses a push over its quota is counted as refused', () async {
      final tightUpstream = OcptRelayStore(':memory:', maxBlobBytes: 100, blobQuotaBytes: 5);
      addTearDown(tightUpstream.close);
      tightUpstream.createProject(
        projectId: 'project-1',
        tokenHash: sha256.convert(utf8.encode(_token)).toString(),
      );
      final tightServer = await shelf_io.serve(
        OcptRelayServer(store: tightUpstream, enrolmentSecret: _enrolmentSecret).handler,
        'localhost',
        0,
      );
      addTearDown(() => tightServer.close(force: true));
      final tightClient = OcptRelayUpstreamClient(
        baseUri: Uri.parse('http://localhost:${tightServer.port}'),
        token: _token,
      );
      addTearDown(tightClient.close);
      _hold(localStore, [1, 2, 3]);
      _hold(localStore, [4, 5, 6]);

      final result = await OcptRelayReconciler(
        store: localStore,
        upstream: tightClient,
      ).reconcileProject(projectId: 'project-1');

      expect(result.blobsPushed, 1);
      expect(result.blobsRefused, 1);
    }, timeout: _timeout);
  });
}
