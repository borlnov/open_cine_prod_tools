// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Builds a changeset envelope distinguishable from any other only by [suffix].
OcptChangesetEnvelope _envelope(String suffix) => OcptChangesetEnvelope(
  changesetId: 'changeset-$suffix',
  originDeviceId: 'device-$suffix',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList('payload-$suffix'.codeUnits),
);

/// A minimal [WebSocketChannel] a test can push incoming messages into through [incoming] and
/// observe whether [sink] was closed through [closed] — everything else this transport never
/// touches (protocol negotiation, close codes) is stubbed to a fixed value.
class _FakeWebSocketChannel with StreamChannelMixin<dynamic> implements WebSocketChannel {
  /// The controller the test pushes incoming frames into.
  final StreamController<dynamic> incoming;

  /// The frames sent through the sink so far.
  final List<dynamic> sent = [];

  /// Whether the sink was closed.
  bool closed = false;

  /// Emit the frames the test pushes.
  @override
  Stream<dynamic> get stream => incoming.stream;

  /// Get a sink that records into this channel.
  @override
  WebSocketSink get sink => _FakeWebSocketSink(this);

  /// Answer that no sub-protocol was negotiated.
  @override
  String? get protocol => null;

  /// Answer that the channel has no close code.
  @override
  int? get closeCode => null;

  /// Answer that the channel has no close reason.
  @override
  String? get closeReason => null;

  /// Answer that the channel is ready at once.
  @override
  Future<void> get ready => Future<void>.value();

  /// Class constructor
  _FakeWebSocketChannel(this.incoming);
}

/// A sink that records what is sent into its channel.
class _FakeWebSocketSink implements WebSocketSink {
  /// The channel the sink records into.
  final _FakeWebSocketChannel _channel;

  /// Answer that the sink is done at once.
  @override
  Future get done => Future<void>.value();

  /// Class constructor
  _FakeWebSocketSink(this._channel);

  /// Record the event as sent.
  @override
  // Matches StreamSink's own untyped signature, which this fake overrides.
  // ignore: avoid_annotating_with_dynamic
  void add(dynamic event) => _channel.sent.add(event);

  /// Ignore the error.
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  /// Ignore the stream.
  @override
  Future addStream(Stream stream) async {}

  /// Mark the channel as closed and close the incoming stream.
  @override
  Future close([int? closeCode, String? closeReason]) async {
    _channel.closed = true;
    await _channel.incoming.close();
  }
}

/// Run the tests of [OcptRelayRemoteStorage].
void main() {
  final relayBaseUri = Uri.parse('https://relay.example.org');
  const projectId = 'project-1';
  const token = 'project-token';

  group('append', () {
    test('sends the envelope JSON and returns the assigned sequence', () async {
      final envelope = _envelope('a');
      late http.Request captured;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async {
          captured = request;

          return http.Response(jsonEncode({'sequence': 7}), 200);
        }),
      );

      final result = await storage.append(envelope);

      expect(result.status, OcptRemoteStorageStatus.ok);
      expect(result.value, const OcptSequenceNumber(7));
      expect(captured.method, 'POST');
      expect(captured.url.path, '/projects/$projectId/changesets');
      expect(captured.headers['Authorization'], 'Bearer $token');
      expect(captured.headers.containsKey('X-Ocpt-Enrolment-Secret'), isFalse);
      expect(jsonDecode(captured.body), envelope.toJson());
    });

    test('includes the enrolment header when the transport has a secret', () async {
      late http.Request captured;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        enrolmentSecret: 'enrol-me',
        httpClient: MockClient((request) async {
          captured = request;

          return http.Response(jsonEncode({'sequence': 1}), 200);
        }),
      );

      await storage.append(_envelope('a'));

      expect(captured.headers['X-Ocpt-Enrolment-Secret'], 'enrol-me');
    });

    test('omits the enrolment header when the transport has none', () async {
      late http.Request captured;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async {
          captured = request;

          return http.Response(jsonEncode({'sequence': 1}), 200);
        }),
      );

      await storage.append(_envelope('a'));

      expect(captured.headers.containsKey('X-Ocpt-Enrolment-Secret'), isFalse);
    });
  });

  group('readSince', () {
    test('sends since and parses the list oldest-first', () async {
      final first = OcptStoredChangeset(
        sequenceNumber: const OcptSequenceNumber(4),
        envelope: _envelope('a'),
      );
      final second = OcptStoredChangeset(
        sequenceNumber: const OcptSequenceNumber(5),
        envelope: _envelope('b'),
      );
      late http.Request captured;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async {
          captured = request;

          return http.Response(jsonEncode([first.toJson(), second.toJson()]), 200);
        }),
      );

      final stored = (await storage.readSince(const OcptSequenceNumber(3))).value!;

      expect(captured.method, 'GET');
      expect(captured.url.path, '/projects/$projectId/changesets');
      expect(captured.url.queryParameters['since'], '3');
      expect(captured.headers['Authorization'], 'Bearer $token');
      expect(stored, [first, second]);
    });
  });

  group('uploadSnapshot', () {
    test('posts the descriptor and base64-encoded bytes', () async {
      const descriptor = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-1',
        sequenceUpTo: OcptSequenceNumber(9),
        byteLength: 4,
        contentDigest: 'digest',
      );
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      late http.Request captured;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async {
          captured = request;

          return http.Response('', 204);
        }),
      );

      await storage.uploadSnapshot(descriptor, bytes);

      expect(captured.method, 'POST');
      expect(captured.url.path, '/projects/$projectId/snapshot');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['descriptor'], descriptor.toJson());
      expect(body['bytes'], base64Encode(bytes));
    });
  });

  group('fetchLatestSnapshot', () {
    test('round-trips the descriptor and bytes', () async {
      const descriptor = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-1',
        sequenceUpTo: OcptSequenceNumber(9),
        byteLength: 4,
        contentDigest: 'digest',
      );
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/projects/$projectId/snapshot');

          return http.Response(
            jsonEncode({'descriptor': descriptor.toJson(), 'bytes': base64Encode(bytes)}),
            200,
          );
        }),
      );

      final result = (await storage.fetchLatestSnapshot()).value;

      expect(result, isNotNull);
      expect(result!.$1, descriptor);
      expect(result.$2, bytes);
    });

    test('maps a 404 to a successful answer with no snapshot', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode(
              const OcptSyncError(
                code: OcptSyncErrorCode.unknownProject,
                message: 'none yet',
              ).toJson(),
            ),
            404,
          ),
        ),
      );

      final result = await storage.fetchLatestSnapshot();
      expect(result.status, OcptRemoteStorageStatus.ok);
      expect(result.value, isNull);
    });
  });

  group('error surfacing', () {
    test('a non-2xx response is rejected with the decoded OcptSyncError', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode(
              const OcptSyncError(code: OcptSyncErrorCode.badToken, message: 'bad token').toJson(),
            ),
            401,
          ),
        ),
      );

      final result = await storage.append(_envelope('a'));

      expect(result.status, OcptRemoteStorageStatus.rejected);
      expect(result.value, isNull);
      expect(
        result.extraInfo,
        isA<OcptSyncError>()
            .having((error) => error.code, 'code', OcptSyncErrorCode.badToken)
            .having((error) => error.message, 'message', 'bad token'),
      );
    });

    test('a request that cannot be made is unreachable, carrying the caught error', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => throw http.ClientException('connection refused')),
      );

      final result = await storage.readSince(OcptSequenceNumber.zero);

      expect(result.status, OcptRemoteStorageStatus.unreachable);
      expect(result.value, isNull);
      expect(
        result.extraInfo,
        isA<OcptSyncTransportFailure>().having(
          (failure) => failure.error,
          'error',
          isA<http.ClientException>(),
        ),
      );
    });

    test('an answer that is not the expected JSON is unreachable', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('<html>oops</html>', 500)),
      );

      expect((await storage.append(_envelope('a'))).status, OcptRemoteStorageStatus.unreachable);
      expect(
        (await storage.uploadSnapshot(
          const OcptSnapshotDescriptor(
            snapshotId: 'snapshot-1',
            sequenceUpTo: OcptSequenceNumber(1),
            byteLength: 1,
            contentDigest: 'digest',
          ),
          Uint8List.fromList([1]),
        )).status,
        OcptRemoteStorageStatus.unreachable,
      );
    });
  });

  group('newWorkStream', () {
    test('emits once per incoming socket message', () async {
      final incoming = StreamController<dynamic>.broadcast();
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) => _FakeWebSocketChannel(incoming),
      );
      addTearDown(incoming.close);

      final events = <void>[];
      final subscription = storage.newWorkStream.listen(events.add);
      addTearDown(subscription.cancel);
      // Let the broadcast controller's onListen callback run before pushing a message.
      await Future<void>.delayed(Duration.zero);

      incoming.add('new-work');
      await Future<void>.delayed(Duration.zero);

      expect(events, hasLength(1));
    });

    test('reconnects after a socket drop instead of ending the stream', () async {
      final firstIncoming = StreamController<dynamic>.broadcast();
      final secondIncoming = StreamController<dynamic>.broadcast();
      var connectCount = 0;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        reconnectDelay: const Duration(milliseconds: 10),
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) {
          connectCount += 1;

          return _FakeWebSocketChannel(connectCount == 1 ? firstIncoming : secondIncoming);
        },
      );
      addTearDown(() {
        if (!firstIncoming.isClosed) {
          unawaited(firstIncoming.close());
        }
        if (!secondIncoming.isClosed) {
          unawaited(secondIncoming.close());
        }
      });

      final events = <void>[];
      final subscription = storage.newWorkStream.listen(events.add);
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);

      expect(connectCount, 1);

      // Simulate the first socket dropping.
      await firstIncoming.close();
      // Wait past the reconnect backoff for the second connect attempt to happen.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(connectCount, 2);

      secondIncoming.add('new-work');
      await Future<void>.delayed(Duration.zero);

      expect(events, hasLength(1));
    }, timeout: const Timeout(Duration(seconds: 5)));
  });

  group('a request that never settles', () {
    test(
      'ends as unreachable when the transport is reconnected, over a client that hangs',
      () async {
        final hanging = _HangingClient();
        final storage = OcptRelayRemoteStorage(
          logger: const SilentLogger(),
          relayBaseUri: relayBaseUri,
          projectId: projectId,
          token: token,
          buildOwnedHttpClient: () => hanging,
        );
        addTearDown(storage.dispose);

        final sent = storage.putBlob('blob-1', Uint8List.fromList([1, 2, 3]));
        final readSince = storage.readSince(OcptSequenceNumber.zero);
        await hanging.requested.future;
        storage.reconnectEventsSocket();

        expect((await sent).status, OcptBlobStatus.unreachable);
        expect((await readSince).status, OcptRemoteStorageStatus.unreachable);
      },
      timeout: const Timeout(Duration(seconds: 5)),
    );

    test('is given up on after the blob time limit, for a blob call only', () async {
      final hanging = _HangingClient();
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        buildOwnedHttpClient: () => hanging,
        blobTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(storage.dispose);

      final listed = await storage.listBlobs();
      expect(listed.status, OcptBlobStatus.unreachable);

      var settled = false;
      unawaited(storage.readSince(OcptSequenceNumber.zero).then((_) => settled = true));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(settled, isFalse);
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('nothing is held of a request once it settled, whatever its end', () async {
      var isAnswering = true;
      final client = MockClient((request) async {
        if (!isAnswering) {
          throw const SocketException('gone');
        }

        return http.Response('[]', 200);
      });
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        buildOwnedHttpClient: () => client,
      );
      addTearDown(storage.dispose);

      final listing = storage.listBlobs();
      expect(storage.requestsInFlightCount, 1);
      expect((await listing).status, OcptBlobStatus.ok);
      expect(storage.requestsInFlightCount, 0);

      isAnswering = false;
      expect((await storage.listBlobs()).status, OcptBlobStatus.unreachable);
      expect(storage.requestsInFlightCount, 0);

      final hanging = _HangingClient();
      final stuck = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        buildOwnedHttpClient: () => hanging,
        blobTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(stuck.dispose);
      expect((await stuck.listBlobs()).status, OcptBlobStatus.unreachable);
      expect(stuck.requestsInFlightCount, 0);
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('a client handed in keeps its requests when the transport is reconnected', () async {
      final hanging = _HangingClient();
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: hanging,
      );
      addTearDown(storage.dispose);

      var settled = false;
      unawaited(storage.listBlobs().then((_) => settled = true));
      await hanging.requested.future;
      storage.reconnectEventsSocket();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(settled, isFalse);
    }, timeout: const Timeout(Duration(seconds: 5)));
  });

  group('reconnectEventsSocket', () {
    test('replaces the client it owns, closing the old one, and leaves a handed-in one', () async {
      final built = <_TrackedClient>[];
      final owning = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        buildOwnedHttpClient: () => _TrackedClient().._remember(built),
        webSocketConnector: (uri) => _FakeWebSocketChannel(StreamController<dynamic>.broadcast()),
      );
      final owningSubscription = owning.newWorkStream.listen((_) {});
      addTearDown(owningSubscription.cancel);
      expect(built, hasLength(1));

      owning.reconnectEventsSocket();

      expect(built, hasLength(2));
      expect(built.first.isClosed, isTrue);
      expect(built.last.isClosed, isFalse);

      final handedIn = _TrackedClient();
      final borrowing = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: handedIn,
        webSocketConnector: (uri) => _FakeWebSocketChannel(StreamController<dynamic>.broadcast()),
      );
      final borrowingSubscription = borrowing.newWorkStream.listen((_) {});
      addTearDown(borrowingSubscription.cancel);

      borrowing.reconnectEventsSocket();

      expect(handedIn.isClosed, isFalse);
    });

    test('replaces the client it owns even when nothing listens to the events', () {
      final built = <_TrackedClient>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        buildOwnedHttpClient: () => _TrackedClient().._remember(built),
      );
      expect(built, hasLength(1));

      storage.reconnectEventsSocket();

      expect(built, hasLength(2));
      expect(built.first.isClosed, isTrue);
      expect(built.last.isClosed, isFalse);
    });

    test('opens a new socket at once and ignores the old one ending late', () async {
      final incoming = <StreamController<dynamic>>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        reconnectDelay: const Duration(milliseconds: 10),
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) {
          final controller = StreamController<dynamic>.broadcast();
          incoming.add(controller);

          return _FakeWebSocketChannel(controller);
        },
      );
      addTearDown(() async {
        for (final controller in incoming) {
          await controller.close();
        }
      });
      final events = <void>[];
      final subscription = storage.newWorkStream.listen(events.add);
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);
      expect(incoming, hasLength(1));

      storage.reconnectEventsSocket();
      expect(incoming, hasLength(2));

      // The dropped socket reports its end: no third connection follows.
      await incoming.first.close();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(incoming, hasLength(2));

      incoming.last.add('new-work');
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('replaces a pending reconnection instead of adding to it', () async {
      final incoming = <StreamController<dynamic>>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        reconnectDelay: const Duration(milliseconds: 100),
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) {
          final controller = StreamController<dynamic>.broadcast();
          incoming.add(controller);

          return _FakeWebSocketChannel(controller);
        },
      );
      addTearDown(() async {
        for (final controller in incoming) {
          await controller.close();
        }
      });
      final subscription = storage.newWorkStream.listen((_) {});
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);

      // The socket drops and a reconnection is waiting when the app comes back.
      await incoming.first.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      storage.reconnectEventsSocket();
      expect(incoming, hasLength(2));

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(incoming, hasLength(2));
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('does nothing while no stream listens', () {
      final incoming = <StreamController<dynamic>>[];
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) {
          final controller = StreamController<dynamic>.broadcast();
          incoming.add(controller);

          return _FakeWebSocketChannel(controller);
        },
      );

      storage.reconnectEventsSocket();

      expect(incoming, isEmpty);
    });
  });

  group('presenceStream', () {
    test('a literal new-work frame goes to newWorkStream, not presenceStream', () async {
      final incoming = StreamController<dynamic>.broadcast();
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) => _FakeWebSocketChannel(incoming),
      );
      addTearDown(incoming.close);

      final newWorkEvents = <void>[];
      final presenceFrames = <String>[];
      final newWorkSubscription = storage.newWorkStream.listen(newWorkEvents.add);
      final presenceSubscription = storage.presenceStream.listen(presenceFrames.add);
      addTearDown(newWorkSubscription.cancel);
      addTearDown(presenceSubscription.cancel);
      await Future<void>.delayed(Duration.zero);

      incoming.add('new-work');
      await Future<void>.delayed(Duration.zero);

      expect(newWorkEvents, hasLength(1));
      expect(presenceFrames, isEmpty);
    });

    test('any other frame goes to presenceStream, not newWorkStream', () async {
      final incoming = StreamController<dynamic>.broadcast();
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) => _FakeWebSocketChannel(incoming),
      );
      addTearDown(incoming.close);

      final newWorkEvents = <void>[];
      final presenceFrames = <String>[];
      final newWorkSubscription = storage.newWorkStream.listen(newWorkEvents.add);
      final presenceSubscription = storage.presenceStream.listen(presenceFrames.add);
      addTearDown(newWorkSubscription.cancel);
      addTearDown(presenceSubscription.cancel);
      await Future<void>.delayed(Duration.zero);

      incoming.add('{"deviceId":"device-a"}');
      await Future<void>.delayed(Duration.zero);

      expect(presenceFrames, ['{"deviceId":"device-a"}']);
      expect(newWorkEvents, isEmpty);
    });

    test('retries after the socket could not be opened', () async {
      final incoming = StreamController<dynamic>.broadcast();
      var connectCount = 0;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        reconnectDelay: const Duration(milliseconds: 10),
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) {
          connectCount += 1;
          if (connectCount == 1) {
            throw const SocketException('unreachable');
          }

          return _FakeWebSocketChannel(incoming);
        },
      );
      addTearDown(incoming.close);

      final subscription = storage.newWorkStream.listen((_) {});
      addTearDown(subscription.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(connectCount, 2);
    });

    test(
      'connecting starts once, shared between newWorkStream and presenceStream listeners',
      () async {
        final incoming = StreamController<dynamic>.broadcast();
        var connectCount = 0;
        final storage = OcptRelayRemoteStorage(
          logger: const SilentLogger(),
          relayBaseUri: relayBaseUri,
          projectId: projectId,
          token: token,
          httpClient: MockClient((request) async => http.Response('', 500)),
          webSocketConnector: (uri) {
            connectCount += 1;

            return _FakeWebSocketChannel(incoming);
          },
        );
        addTearDown(incoming.close);

        final newWorkSubscription = storage.newWorkStream.listen((_) {});
        final presenceSubscription = storage.presenceStream.listen((_) {});
        addTearDown(newWorkSubscription.cancel);
        addTearDown(presenceSubscription.cancel);
        await Future<void>.delayed(Duration.zero);

        expect(connectCount, 1);
      },
    );
  });

  group('sendPresence', () {
    test('writes the opaque payload to the connected socket', () async {
      final incoming = StreamController<dynamic>.broadcast();
      late _FakeWebSocketChannel channel;
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
        webSocketConnector: (uri) => channel = _FakeWebSocketChannel(incoming),
      );
      addTearDown(incoming.close);

      final subscription = storage.presenceStream.listen((_) {});
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);

      storage.sendPresence('a presence payload');

      expect(channel.sent, ['a presence payload']);
    });

    test('is a silent no-op while the socket is not connected', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: relayBaseUri,
        projectId: projectId,
        token: token,
        httpClient: MockClient((request) async => http.Response('', 500)),
      );

      expect(() => storage.sendPresence('a presence payload'), returnsNormally);
    });
  });

  group('connection timeout', () {
    test("is ten seconds, instead of the operating system's", () {
      expect(OcptRelayRemoteStorage.connectionTimeout, const Duration(seconds: 10));
    });

    test('is what the default HTTP client is built with', () {
      final client = OcptRelayRemoteStorage.buildDefaultHttpClient();
      addTearDown(client.close);

      expect(client.connectionTimeout, OcptRelayRemoteStorage.connectionTimeout);
    });

    test(
      'a transport with no injected client answers unreachable on a refused connection',
      () async {
        // A port nothing listens on answers a refusal at once: this only checks that the default
        // client is wired and its failures keep being mapped, since no unroutable address can be
        // relied on to hang the same way on every machine.
        final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = probe.port;
        await probe.close();
        final storage = OcptRelayRemoteStorage(
          logger: const SilentLogger(),
          relayBaseUri: Uri.parse('http://127.0.0.1:$port/'),
          projectId: projectId,
          token: token,
        );
        addTearDown(storage.dispose);

        final result = await storage.readSince(OcptSequenceNumber.zero);

        expect(result.status, OcptRemoteStorageStatus.unreachable);
      },
    );
  });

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
        (await storage.replaceChangeset(changeset)).status,
        OcptRemoteStorageStatus.unsupported,
      );
      expect((await storage.readHistoryMark()).status, OcptRemoteStorageStatus.unsupported);
      expect((await storage.writeHistoryMark(null)).status, OcptRemoteStorageStatus.unsupported);
    });

    test('a 404 of ours is a refusal', () async {
      const error = OcptSyncError(code: OcptSyncErrorCode.unknownChangeset, message: 'none');
      final storage = answering(404, jsonEncode(error.toJson()));

      final replaced = await storage.replaceChangeset(changeset);

      expect(replaced.status, OcptRemoteStorageStatus.rejected);
      expect(replaced.extraInfo, error);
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
      expect((await storage.replaceChangeset(changeset)).status, OcptRemoteStorageStatus.ok);
      expect(requests.map((request) => '${request.method} ${request.url.path}'), [
        'GET /projects/project-1/history-mark',
        'PUT /projects/project-1/history-mark',
        'PUT /projects/project-1/changesets/3',
      ]);
    });
  });
}

/// An HTTP client that answers nothing and notes whether it was closed.
class _TrackedClient extends http.BaseClient {
  /// Whether [close] ran.
  bool isClosed = false;

  /// Answer a failure, since no test sends through it.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future.error(StateError('not used'));

  /// Add this client to [clients].
  void _remember(List<_TrackedClient> clients) => clients.add(this);

  /// Note the client is closed.
  @override
  void close() => isClosed = true;
}

/// An HTTP client whose requests never answer by themselves.
class _HangingClient extends http.BaseClient {
  /// Completes when the first request was sent.
  final Completer<void> requested = Completer<void>();

  /// Never answer, only note the request.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!requested.isCompleted) {
      requested.complete();
    }

    return Completer<http.StreamedResponse>().future;
  }
}
