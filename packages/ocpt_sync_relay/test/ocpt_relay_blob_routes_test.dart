// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

/// The bearer token of the project the tests create.
const _token = 'token-1';

/// Get the blob id of [bytes]: their SHA-256 digest.
String _idOf(List<int> bytes) => sha256.convert(bytes).toString();

/// Send a request of [method] to [path] through [handler], with [token] as bearer when given.
Future<shelf.Response> _send(
  shelf.Handler handler,
  String method,
  String path, {
  String? token = _token,
  Stream<List<int>>? body,
  Map<String, String> headers = const {},
}) async => handler(
  shelf.Request(
    method,
    Uri.parse('http://relay.test$path'),
    headers: {if (token != null) 'authorization': 'Bearer $token', ...headers},
    body: body,
  ),
);

/// Send a `PUT` of [bytes] under [blobId] to project-1.
Future<shelf.Response> _put(
  shelf.Handler handler,
  String blobId,
  List<int> bytes, {
  String? token = _token,
  String projectId = 'project-1',
}) => _send(
  handler,
  'PUT',
  '/projects/$projectId/blobs/$blobId',
  token: token,
  body: Stream.value(bytes),
);

/// Read the [OcptSyncErrorCode] [response]'s body carries.
Future<OcptSyncErrorCode> _errorCodeOf(shelf.Response response) async =>
    OcptSyncError.fromJson(jsonDecode(await response.readAsString()) as Map<String, dynamic>).code;

/// Run the blob route tests of [OcptRelayServer].
void main() {
  group('OcptRelayServer blob routes', () {
    late OcptRelayStore store;
    late OcptRelayServer server;
    late shelf.Handler handler;
    final events = <String>[];

    setUp(() {
      events.clear();
      store = OcptRelayStore(':memory:', maxBlobBytes: 16, blobQuotaBytes: 40);
      server = OcptRelayServer(store: store, enrolmentSecret: 'secret', onEvent: events.add);
      handler = server.handler;
      store.createProject(
        projectId: 'project-1',
        tokenHash: sha256.convert(utf8.encode(_token)).toString(),
      );
      store.createProject(
        projectId: 'project-2',
        tokenHash: sha256.convert(utf8.encode('token-2')).toString(),
      );
    });

    tearDown(() => store.close());

    test('a delete removes the blob, records it and answers 204', () async {
      final bytes = [1, 2, 3, 4];
      final id = _idOf(bytes);
      await _put(handler, id, bytes);

      final deleted = await _send(handler, 'DELETE', '/projects/project-1/blobs/$id');
      final again = await _send(handler, 'DELETE', '/projects/project-1/blobs/$id');

      expect(deleted.statusCode, 204);
      expect(again.statusCode, 204);
      expect(store.hasBlob('project-1', id), isFalse);
      expect(store.listBlobDeletions('project-1'), hasLength(1));
      expect((await _put(handler, id, bytes)).statusCode, 204);
      expect(store.hasBlob('project-1', id), isTrue);
    });

    test('a delete under a malformed id is 400 malformed', () async {
      final response = await _send(handler, 'DELETE', '/projects/project-1/blobs/not-a-digest');

      expect(response.statusCode, 400);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.malformed);
    });

    test('a delete needs the token of the project', () async {
      final bytes = [1, 2];
      final id = _idOf(bytes);
      await _put(handler, id, bytes);

      final none = await _send(handler, 'DELETE', '/projects/project-1/blobs/$id', token: null);
      final other = await _send(
        handler,
        'DELETE',
        '/projects/project-1/blobs/$id',
        token: 'token-2',
      );

      expect(none.statusCode, 401);
      expect(other.statusCode, 401);
      expect(store.hasBlob('project-1', id), isTrue);
    });

    test('deletions posted are applied, listed and answered with what was deleted since', () async {
      final bytes = [1, 2];
      final id = _idOf(bytes);
      await _put(handler, id, bytes);
      final mark = store.deletionMark('project-1');
      store.deleteBlob('project-1', _idOf([3]));
      final deletion = OcptBlobDeletion(
        deletionId: '0f0e0d0c-0b0a-4908-8706-050403020100',
        blobId: id,
      );

      final post = await _send(
        handler,
        'POST',
        '/projects/project-1/blob-deletions',
        body: Stream.value(
          utf8.encode(
            jsonEncode({
              'since': mark,
              'deletions': [deletion.toJson()],
            }),
          ),
        ),
      );
      final list = await _send(handler, 'GET', '/projects/project-1/blob-deletions');

      expect(post.statusCode, 200);
      final answer = jsonDecode(await post.readAsString()) as Map<String, dynamic>;
      expect(answer['deletedSince'], [
        _idOf([3]),
      ]);
      expect(answer['mark'], store.deletionMark('project-1'));
      expect(store.hasBlob('project-1', id), isFalse);
      final listed = jsonDecode(await list.readAsString()) as Map<String, dynamic>;
      expect(listed['mark'], store.deletionMark('project-1'));
      expect(listed['deletions'], contains(equals(deletion.toJson())));
    });

    test('a put held back by a delete asked since the given mark is 409', () async {
      final bytes = [4, 4];
      final id = _idOf(bytes);
      final mark = store.deletionMark('project-1');
      await _send(handler, 'DELETE', '/projects/project-1/blobs/$id');

      final response = await _send(
        handler,
        'PUT',
        '/projects/project-1/blobs/$id',
        body: Stream.value(bytes),
        headers: {'x-ocpt-unless-deleted-after': '$mark'},
      );

      expect(response.statusCode, 409);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.deletedMeanwhile);
      expect(store.hasBlob('project-1', id), isFalse);
    });

    test('a request of deletions that is not one is 400 malformed', () async {
      for (final body in [
        'nonsense',
        jsonEncode({'since': 0, 'deletions': 'x'}),
        jsonEncode({
          'since': 0,
          'deletions': [
            {'deletionId': 'x', 'blobId': 'a' * 64},
          ],
        }),
      ]) {
        final response = await _send(
          handler,
          'POST',
          '/projects/project-1/blob-deletions',
          body: Stream.value(utf8.encode(body)),
        );

        expect(response.statusCode, 400);
        expect(await _errorCodeOf(response), OcptSyncErrorCode.malformed);
      }
      expect(store.listBlobDeletions('project-1'), isEmpty);
    });

    test('a request of too many deletions, or of too large a body, is 413', () async {
      final tooMany = jsonEncode({
        'since': 0,
        'deletions': [
          for (var index = 0; index <= maxBlobDeletionsPerRequest; index += 1)
            OcptBlobDeletion(
              deletionId: '0f0e0d0c-0b0a-4908-8706-050403020100',
              blobId: 'a' * 64,
            ).toJson(),
        ],
      });
      for (final body in [tooMany, ' ' * (maxBlobDeletionsBodyBytes + 1)]) {
        final response = await _send(
          handler,
          'POST',
          '/projects/project-1/blob-deletions',
          body: Stream.value(utf8.encode(body)),
        );

        expect(response.statusCode, 413);
      }
      expect(store.listBlobDeletions('project-1'), isEmpty);
    });

    test('the deletion routes need the token of the project', () async {
      final list = await _send(handler, 'GET', '/projects/project-1/blob-deletions', token: null);
      final post = await _send(handler, 'POST', '/projects/project-1/blob-deletions', token: null);

      expect(list.statusCode, 401);
      expect(post.statusCode, 401);
    });

    test('a put is stored, answers 204 and is read back raw', () async {
      final bytes = [1, 2, 3, 4];
      final id = _idOf(bytes);

      final put = await _put(handler, id, bytes);
      final get = await _send(handler, 'GET', '/projects/project-1/blobs/$id');

      expect(put.statusCode, 204);
      expect(get.statusCode, 200);
      expect(get.headers['content-type'], 'application/octet-stream');
      expect(await get.read().expand((chunk) => chunk).toList(), bytes);
    });

    test('a second put of the same blob succeeds and stores it once', () async {
      final bytes = [1, 2, 3, 4];
      final id = _idOf(bytes);

      await _put(handler, id, bytes);
      final second = await _put(handler, id, bytes);

      expect(second.statusCode, 204);
      expect(store.blobBytesUsed('project-1'), 4);
    });

    test('a put whose body does not hash to the id is 400 malformed and not stored', () async {
      final response = await _put(handler, _idOf([9, 9]), [1, 2, 3]);

      expect(response.statusCode, 400);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.malformed);
      expect(store.listBlobIds('project-1'), isEmpty);
    });

    test('a put under a malformed id is 400 malformed', () async {
      final response = await _put(handler, 'not-a-digest', [1]);

      expect(response.statusCode, 400);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.malformed);
    });

    test('a body declared over the cap is 413 payloadTooLarge', () async {
      final bytes = List.filled(17, 1);

      final response = await _send(
        handler,
        'PUT',
        '/projects/project-1/blobs/${_idOf(bytes)}',
        body: Stream.value(bytes),
        headers: {'content-length': '17'},
      );

      expect(response.statusCode, 413);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.payloadTooLarge);
      expect(store.listBlobIds('project-1'), isEmpty);
    });

    test('a streamed body past the cap is cut off at the cap, never read whole', () async {
      var chunksPulled = 0;
      Stream<List<int>> endless() async* {
        while (true) {
          chunksPulled += 1;
          yield List.filled(10, 1);
        }
      }

      final response = await _send(
        handler,
        'PUT',
        '/projects/project-1/blobs/${_idOf([1])}',
        body: endless(),
      );

      expect(response.statusCode, 413);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.payloadTooLarge);
      expect(chunksPulled, lessThan(5));
    });

    test(
      'a put past the project quota is 507 quotaExceeded, another project is unaffected',
      () async {
        final first = List.filled(16, 1);
        final second = List.filled(16, 2);
        final third = List.filled(16, 3);
        await _put(handler, _idOf(first), first);
        await _put(handler, _idOf(second), second);

        final refused = await _put(handler, _idOf(third), third);
        final otherProject = await _put(
          handler,
          _idOf(third),
          third,
          token: 'token-2',
          projectId: 'project-2',
        );

        expect(refused.statusCode, 507);
        expect(await _errorCodeOf(refused), OcptSyncErrorCode.quotaExceeded);
        expect(otherProject.statusCode, 204);
      },
    );

    test('an unknown blob is 404 unknownBlob on GET and 404 with the header on HEAD', () async {
      final id = _idOf([5]);

      final get = await _send(handler, 'GET', '/projects/project-1/blobs/$id');
      final head = await _send(handler, 'HEAD', '/projects/project-1/blobs/$id');

      expect(get.statusCode, 404);
      expect(await _errorCodeOf(get), OcptSyncErrorCode.unknownBlob);
      expect(head.statusCode, 404);
      expect(head.headers['x-ocpt-error'], 'unknownBlob');
      expect(await head.readAsString(), isEmpty);
    });

    test('HEAD answers 200 with no body for a blob the project holds', () async {
      final bytes = [1, 2];
      await _put(handler, _idOf(bytes), bytes);

      final head = await _send(handler, 'HEAD', '/projects/project-1/blobs/${_idOf(bytes)}');

      expect(head.statusCode, 200);
      expect(await head.readAsString(), isEmpty);
    });

    test('the list answers the ids the project holds, as a JSON array of strings', () async {
      final a = [1];
      final b = [2];
      await _put(handler, _idOf(a), a);
      await _put(handler, _idOf(b), b);
      await _put(handler, _idOf([3]), [3], token: 'token-2', projectId: 'project-2');

      final response = await _send(handler, 'GET', '/projects/project-1/blobs');

      expect(response.statusCode, 200);
      expect(jsonDecode(await response.readAsString()), ([_idOf(a), _idOf(b)]..sort()));
    });

    test('a blob of one project is not readable through another', () async {
      final bytes = [1, 2];
      await _put(handler, _idOf(bytes), bytes);

      final response = await _send(
        handler,
        'GET',
        '/projects/project-2/blobs/${_idOf(bytes)}',
        token: 'token-2',
      );

      expect(response.statusCode, 404);
      expect(await _errorCodeOf(response), OcptSyncErrorCode.unknownBlob);
    });

    test('every blob route refuses a missing or bad token with 401', () async {
      final id = _idOf([1]);
      for (final token in [null, 'wrong']) {
        final put = await _put(handler, id, [1], token: token);
        final get = await _send(handler, 'GET', '/projects/project-1/blobs/$id', token: token);
        final head = await _send(handler, 'HEAD', '/projects/project-1/blobs/$id', token: token);
        final list = await _send(handler, 'GET', '/projects/project-1/blobs', token: token);

        expect([put, get, head, list].map((r) => r.statusCode), everyElement(401));
        expect(head.headers['x-ocpt-error'], 'badToken');
        expect(await _errorCodeOf(put), OcptSyncErrorCode.badToken);
      }
    });

    test(
      'every blob route answers 404 unknownProject for a project the relay does not know',
      () async {
        final id = _idOf([1]);

        final put = await _put(handler, id, [1], projectId: 'nobody');
        final get = await _send(handler, 'GET', '/projects/nobody/blobs/$id');
        final head = await _send(handler, 'HEAD', '/projects/nobody/blobs/$id');
        final list = await _send(handler, 'GET', '/projects/nobody/blobs');

        expect([put, get, head, list].map((r) => r.statusCode), everyElement(404));
        expect(await _errorCodeOf(put), OcptSyncErrorCode.unknownProject);
        expect(await _errorCodeOf(list), OcptSyncErrorCode.unknownProject);
        expect(head.headers['x-ocpt-error'], 'unknownProject');
        expect(store.findProject('nobody'), isNull);
      },
    );

    test('a newly stored blob is reported to onEvent, a repeat is not', () async {
      final bytes = [1];
      await _put(handler, _idOf(bytes), bytes);
      await _put(handler, _idOf(bytes), bytes);

      expect(events.where((event) => event.startsWith('blob stored')), hasLength(1));
    });
  });
}
