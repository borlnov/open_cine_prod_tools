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
    var cannotDelete = false;
    void Function(String point)? before;
    void Function(String point)? after;

    setUp(() async {
      before = null;
      after = null;
      oldRelay = false;
      cannotDelete = false;
      upstreamStore = OcptRelayStore(':memory:');
      localStore = OcptRelayStore(':memory:');
      upstreamStore.createProject(
        projectId: 'project-1',
        tokenHash: sha256.convert(utf8.encode(_token)).toString(),
      );
      final server = OcptRelayServer(store: upstreamStore, enrolmentSecret: _enrolmentSecret);
      httpServer = await shelf_io.serve(
        (request) async {
          if (oldRelay && request.url.path.contains('/blobs') ||
              cannotDelete && request.url.path.contains('/blob-deletions')) {
            return shelf.Response.notFound('Route not found');
          }

          final point = '${request.method} ${request.url.pathSegments.skip(2).join('/')}';
          before?.call(point);
          final response = await server.handler(request);
          after?.call(point);

          return response;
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

    test('a blob deleted here is deleted upstream and comes back to neither', () async {
      final id = _hold(localStore, [1, 1]);
      await reconciler.reconcileProject(projectId: 'project-1');
      localStore.deleteBlob('project-1', id);

      final first = await reconciler.reconcileProject(projectId: 'project-1');
      final second = await reconciler.reconcileProject(projectId: 'project-1');

      expect((first.deletionsPushed, first.deletionsPulled), (1, 0));
      expect((first.blobsPushed, first.blobsPulled), (0, 0));
      expect((second.deletionsPushed, second.deletionsPulled), (0, 0));
      expect(localStore.hasBlob('project-1', id), isFalse);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
      expect(
        upstreamStore.listBlobDeletions('project-1'),
        localStore.listBlobDeletions('project-1'),
      );
    }, timeout: _timeout);

    test('a blob deleted upstream is deleted here', () async {
      final id = _hold(upstreamStore, [2, 2]);
      await reconciler.reconcileProject(projectId: 'project-1');
      upstreamStore.deleteBlob('project-1', id);

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect((result.deletionsPushed, result.deletionsPulled), (0, 1));
      expect(localStore.hasBlob('project-1', id), isFalse);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
    }, timeout: _timeout);

    test('a blob put again after a deletion both know of travels again', () async {
      final id = _hold(localStore, [1, 1]);
      await reconciler.reconcileProject(projectId: 'project-1');
      localStore.deleteBlob('project-1', id);
      await reconciler.reconcileProject(projectId: 'project-1');
      _hold(localStore, [1, 1]);

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect((result.deletionsPushed, result.deletionsPulled), (0, 0));
      expect(result.blobsPushed, 1);
      expect(localStore.hasBlob('project-1', id), isTrue);
      expect(upstreamStore.hasBlob('project-1', id), isTrue);
    }, timeout: _timeout);

    test('an upstream that cannot delete still reconciles blobs, and is reported', () async {
      cannotDelete = true;
      final deleted = _hold(localStore, [1, 1]);
      _hold(upstreamStore, [1, 1]);
      localStore.deleteBlob('project-1', deleted);
      _hold(localStore, [2, 2]);

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect(result.deletionsSupported, isFalse);
      expect(result.blobsSupported, isTrue);
      expect((result.blobsPushed, result.blobsPulled), (1, 1));
      expect(localStore.hasBlob('project-1', deleted), isTrue);
    }, timeout: _timeout);

    test('a blob deleted on either side while a run goes on ends up gone from both', () async {
      final bytes = [7, 7, 7];
      final id = _idOf(bytes);
      final points = [
        'POST changesets',
        'GET changesets',
        'GET blob-deletions',
        'POST blob-deletions',
        'GET blobs',
        'PUT blobs/$id',
        'GET blobs/$id',
      ];
      final reached = <String>{};
      final failures = <String>[];
      var run = 0;

      for (final holders in ['both', 'local', 'upstream']) {
        for (final side in ['local', 'upstream']) {
          for (final point in points) {
            for (final when in ['before', 'after']) {
              // A delete asked of the upstream before it first hears of the run cannot be told
              // from one asked earlier, and this one adds no record (the file was deleted there
              // by an earlier iteration).
              if (side == 'upstream' && when == 'before' && point == 'GET blob-deletions') {
                continue;
              }
              before = null;
              after = null;
              run += 1;
              for (final store in [localStore, upstreamStore]) {
                for (final held in store.listBlobIds('project-1')) {
                  store.deleteBlob('project-1', held);
                }
              }
              // A changeset to push, and a deletion to send, so that every call is made.
              localStore.append('project-1', _envelope('change-$run'));
              final other = _hold(localStore, [run % 250, 1]);
              localStore.deleteBlob('project-1', other);
              if (holders != 'upstream') {
                _hold(localStore, bytes);
              }
              if (holders != 'local') {
                _hold(upstreamStore, bytes);
              }

              var done = false;
              void deleteAt(String reachedPoint) {
                if (done || reachedPoint != point) {
                  return;
                }
                done = true;
                (side == 'local' ? localStore : upstreamStore).deleteBlob('project-1', id);
              }

              if (when == 'before') {
                before = deleteAt;
              } else {
                after = deleteAt;
              }
              await reconciler.reconcileProject(projectId: 'project-1');
              if (!done) {
                continue;
              }
              reached.add(point);
              before = null;
              after = null;
              await reconciler.reconcileProject(projectId: 'project-1');
              await reconciler.reconcileProject(projectId: 'project-1');

              final here = localStore.hasBlob('project-1', id);
              final there = upstreamStore.hasBlob('project-1', id);
              if (here || there) {
                failures.add('held by $holders, deleted $side $when $point: $here/$there');
              }
            }
          }
        }
      }

      expect(reached, points.toSet());
      expect(failures, isEmpty);
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('a file put back here during a run is not deleted by it', () async {
      final bytes = [6, 6];
      final id = _hold(localStore, bytes);
      _hold(upstreamStore, bytes);
      final other = _hold(localStore, [5, 5]);
      before = (point) {
        if (point == 'POST blob-deletions') {
          localStore.deleteBlob('project-1', id);
        }
        if (point == 'PUT blobs/$other') {
          _hold(localStore, bytes);
        }
      };

      await reconciler.reconcileProject(projectId: 'project-1');

      expect(upstreamStore.hasBlob('project-1', id), isTrue);
      before = null;
      await reconciler.reconcileProject(projectId: 'project-1');
      expect(localStore.hasBlob('project-1', id), isTrue);
      expect(upstreamStore.hasBlob('project-1', id), isTrue);
    }, timeout: _timeout);

    test('a delete recording nothing new still stops the copy on its way', () async {
      final id = _hold(upstreamStore, [8, 8]);
      upstreamStore.deleteBlob('project-1', id);
      await reconciler.reconcileProject(projectId: 'project-1');
      _hold(localStore, [8, 8]);
      before = (point) {
        if (point == 'PUT blobs/$id') {
          upstreamStore.deleteBlob('project-1', id);
        }
      };

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect(result.blobsPushed, 0);
      expect(result.blobsRefused, 0);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
      before = null;
      await reconciler.reconcileProject(projectId: 'project-1');
      expect(localStore.hasBlob('project-1', id), isFalse);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
    }, timeout: _timeout);

    test('a delete recording nothing new here still stops the copy coming in', () async {
      final id = _hold(localStore, [9, 9]);
      localStore.deleteBlob('project-1', id);
      await reconciler.reconcileProject(projectId: 'project-1');
      _hold(upstreamStore, [9, 9]);
      after = (point) {
        if (point == 'GET blobs/$id') {
          localStore.deleteBlob('project-1', id);
        }
      };

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect(result.blobsPulled, 0);
      expect(localStore.hasBlob('project-1', id), isFalse);
      after = null;
      await reconciler.reconcileProject(projectId: 'project-1');
      expect(localStore.hasBlob('project-1', id), isFalse);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
    }, timeout: _timeout);

    test('a blob deleted on a relay that never held it goes from the other', () async {
      final id = _hold(upstreamStore, [6, 6]);
      localStore.deleteBlob('project-1', id);

      await reconciler.reconcileProject(projectId: 'project-1');

      expect(localStore.hasBlob('project-1', id), isFalse);
      expect(upstreamStore.hasBlob('project-1', id), isFalse);
    }, timeout: _timeout);

    test('more deletions than one request takes are all sent', () async {
      for (var index = 0; index <= maxBlobDeletionsPerRequest; index += 1) {
        localStore.deleteBlob('project-1', index.toRadixString(16).padLeft(64, '0'));
      }

      final result = await reconciler.reconcileProject(projectId: 'project-1');

      expect(result.deletionsPushed, maxBlobDeletionsPerRequest + 1);
      expect(
        upstreamStore.listBlobDeletions('project-1'),
        hasLength(maxBlobDeletionsPerRequest + 1),
      );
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
