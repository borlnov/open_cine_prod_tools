// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_codec_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A function establishing a WebSocket connection to [uri], returning the channel a caller reads
/// events from. [OcptRelayRemoteStorage] takes one as a constructor parameter so a test can hand it
/// a fake backed by a plain `StreamController` instead of opening a real socket.
typedef OcptWebSocketConnector = WebSocketChannel Function(Uri uri);

/// An [OcptRemoteStorage] talking to `packages/ocpt_sync_relay`'s five routes over HTTP and a
/// WebSocket — see `docs/architecture/sync.md` and
/// `docs/adr/0009-offline-first-sync-through-a-domain-blind-relay.md`.
///
/// This class never imports `ocpt_sync_relay`: per ADR 0009, the app never depends on the relay
/// package, and speaks to it purely through `ocpt_sync_protocol`'s wire types and opaque bytes,
/// exactly as [OcptRemoteStorage] itself requires. The wire shapes below mirror
/// `OcptRelayServer`'s own doc comment one for one:
///
/// - `POST /projects/<projectId>/changesets` — body [OcptChangesetEnvelope.toJson]; `200` with
///   `{"sequence": <int>}`.
/// - `GET /projects/<projectId>/changesets?since=<seq>` — `since` always sent; `200` with a JSON
///   list of [OcptStoredChangeset.toJson], oldest first.
/// - `POST /projects/<projectId>/snapshot` — body
///   `{"descriptor": <OcptSnapshotDescriptor.toJson()>, "bytes": "<base64>"}`; `204`.
/// - `GET /projects/<projectId>/snapshot` — `200` with the same shape as the upload body, or `404`
///   when the project has no snapshot yet.
/// - `PUT /projects/<projectId>/blobs/<blobId>` — the raw bytes as the body; `204`, `413` when over
///   the relay's cap for one blob, `507` when past the project's room.
/// - `GET /projects/<projectId>/blobs/<blobId>` — `200` with the raw bytes, or `404` `unknownBlob`.
/// - `HEAD /projects/<projectId>/blobs/<blobId>` — `200` or `404`, no body: the refusal is named by
///   the `X-Ocpt-Error` header.
/// - `GET /projects/<projectId>/blobs` — `200` with the JSON list of the blob ids held.
/// - `GET /projects/<projectId>/events` — a WebSocket, bidirectional. An inbound message equal to
///   [_newWorkFrame] is an opaque "new work" ping, react to arrival only; any other inbound message
///   is a peer's opaque presence frame ([presenceStream]). Outbound, [sendPresence] writes an
///   opaque frame of its own for the relay to fan out to this project's other subscribers.
///
/// Every route is authenticated with `Authorization: Bearer <token>`; an append that might be the
/// first request ever made for [projectId] also carries `X-Ocpt-Enrolment-Secret` when
/// [enrolmentSecret] is set (see that field's own doc comment). A non-2xx response is decoded as
/// [OcptSyncError] and answered as [OcptRemoteStorageStatus.rejected], except the snapshot route's
/// `404`, which [fetchLatestSnapshot] maps to `null` per its own contract.
class OcptRelayRemoteStorage extends AbsOcptService implements OcptRemoteStorage {
  /// How long a connection to the relay may take to be established before it is given up on: the
  /// operating system alone waits minutes for a host that does not answer (more than two on
  /// Linux), which leaves a person looking at a spinner for as long. Applies to the HTTP requests
  /// and to the `events` WebSocket alike.
  static const connectionTimeout = Duration(seconds: 10);

  /// How long a blob request (get, put, list, head or delete) may stay unanswered before it is
  /// given up on and answered as unreachable, so that a relay gone silent cannot block the
  /// transfers for ever.
  /// The changeset calls carry no such limit: a snapshot may legitimately take long.
  static const defaultBlobTimeout = Duration(minutes: 5);

  /// The name of the HTTP header carrying the bearer token.
  static const _authorizationHeader = 'Authorization';

  /// The name of the HTTP header carrying the enrolment secret.
  static const _enrolmentSecretHeader = 'X-Ocpt-Enrolment-Secret';

  /// The name of the HTTP header naming the error code of an answer with no body.
  static const _errorHeader = 'x-ocpt-error';

  /// The content type of a raw blob.
  static const _contentTypeOctetStream = 'application/octet-stream';

  /// The name of the HTTP content type header.
  static const _contentTypeHeader = 'Content-Type';

  /// The content type of a JSON request body.
  static const _contentTypeJson = 'application/json';

  /// The query parameter holding the cursor [readSince] reads after.
  static const _sinceParam = 'since';

  /// The JSON key of the sequence number in the relay's answer.
  static const _sequenceKey = 'sequence';

  /// The literal frame `OcptRelayServer` sends on new work — mirrors its own `_newWorkPing`
  /// constant, which this class never imports (per this file's own doc comment) so it is repeated
  /// here instead. Every other inbound frame on the `events` socket is routed to [presenceStream].
  static const _newWorkFrame = 'new-work';

  /// The relay instance this transport talks to, e.g. `https://relay.example.org/`.
  final Uri relayBaseUri;

  /// The project this transport reads and writes, as the relay names it in every route.
  final String projectId;

  /// The bearer token authenticating every request this transport makes against [projectId].
  final String token;

  /// The instance-wide secret letting [append] create [projectId] on the relay the first time it
  /// is pushed there, or null when this pairing never needs to create a project (see the
  /// constructor's own doc comment).
  final String? enrolmentSecret;

  /// How long [newWorkStream] waits after a dropped socket before reconnecting.
  final Duration reconnectDelay;

  /// The HTTP client every request goes through. A transport that created it itself replaces it
  /// by [reconnectEventsSocket], so it is not final.
  http.Client _httpClient;

  /// True when this transport created [_httpClient] itself (no [http.Client] was handed in), and
  /// so must close it itself from [dispose] rather than leaving that to whoever owns the client it
  /// was given.
  final bool _ownsHttpClient;

  /// How long a blob request may stay unanswered.
  final Duration _blobTimeout;

  /// The requests waiting for their answer, each held by nothing else once it settled, so that no
  /// answer stays in memory. [reconnectEventsSocket] ends those sent with the client it retires at
  /// once, since closing a client by force does not end a request over TLS until its write buffer
  /// drains. The requests of a client handed in are never ended that way.
  final Set<Completer<Object?>> _requestsInFlight = {};

  /// Builds the client this transport owns when none was handed in.
  final http.Client Function() _buildOwnedHttpClient;

  /// Opens the `events` socket.
  final OcptWebSocketConnector _webSocketConnector;

  /// The controller behind [newWorkStream], or null until the stream is first listened to.
  StreamController<void>? _newWorkController;

  /// The controller behind [presenceStream], or null until the stream is first listened to.
  StreamController<String>? _presenceController;

  /// The `events` socket currently open, or null while none is.
  WebSocketChannel? _activeSocket;

  /// The subscription to the frames of [_activeSocket], or null while none is open.
  StreamSubscription<Object?>? _activeSocketSubscription;

  /// The timer of the scheduled reconnection, or null while none is waiting.
  Timer? _reconnectTimer;

  /// Whether a stream has a listener, so the `events` socket should be open.
  bool _socketWanted;

  /// Get how many requests wait for their answer: none is held once it settled.
  @visibleForTesting
  int get requestsInFlightCount => _requestsInFlight.length;

  /// Get a broadcast stream emitting one event per opaque ping the relay's `events` WebSocket
  /// sends.
  ///
  /// Connecting starts once either this stream or [presenceStream] gets its first listener, and
  /// stops once both have no listener left, so an unpaired or idle transport never holds a socket
  /// open. While listened to, a dropped connection (the relay restarting, a network blip) is
  /// retried every [reconnectDelay] until it succeeds again; per
  /// [OcptRemoteStorage.newWorkStream]'s own contract, nothing is emitted while disconnected — a
  /// caller falls back to polling [readSince] during that window, exactly as it would for a
  /// transport with no push channel at all.
  @override
  Stream<void> get newWorkStream {
    // This controller lives for as long as the transport itself and is closed by dispose(), not
    // at the end of this getter — the lint cannot see that far.
    // ignore: close_sinks
    final controller = _newWorkController ??= StreamController<void>.broadcast(
      onListen: _startWatchingEvents,
      onCancel: _stopWatchingEvents,
    );

    return controller.stream;
  }

  /// Get a broadcast stream emitting every frame the `events` WebSocket receives other than the
  /// literal
  /// [_newWorkFrame] — a peer's own opaque presence payload, sent through its
  /// [OcptRemoteStorage.sendPresence].
  ///
  /// Shares the same underlying socket and reconnect logic as [newWorkStream]: connecting starts
  /// once either stream gets its first listener and stops once both are idle, and per
  /// [OcptRemoteStorage.presenceStream]'s own contract, nothing is emitted while disconnected.
  @override
  Stream<String> get presenceStream {
    // Lives for as long as the transport and is closed by dispose(), exactly like
    // [_newWorkController] above.
    // ignore: close_sinks
    final controller = _presenceController ??= StreamController<String>.broadcast(
      onListen: _startWatchingEvents,
      onCancel: _stopWatchingEvents,
    );

    return controller.stream;
  }

  /// Create a transport talking to the relay at [relayBaseUri] for [projectId], authenticating
  /// every request with [token].
  ///
  /// [enrolmentSecret] is only ever needed the first time this project is pushed to a relay that
  /// has never heard of it — the relay creates the project on that first append and ignores the
  /// header on every request after, so this class does not track whether creation already
  /// happened: when [enrolmentSecret] is set, [append] sends it every time, which is harmless once
  /// the project exists and keeps this class simple. A caller that knows creation has already
  /// succeeded (a previously paired project) simply does not pass one.
  ///
  /// [httpClient] defaults to a fresh [http.Client] and [webSocketConnector] to
  /// [IOWebSocketChannel.connect] carrying the bearer header — both are injectable so a test can
  /// substitute a `package:http/testing.dart` `MockClient` and a fake connector instead of a live
  /// relay.
  /// [reconnectDelay] is the backoff [newWorkStream] waits before reconnecting a dropped socket;
  /// its default is a sensible value for a real relay, and a test passes a short one so a
  /// regression in the reconnect path fails fast instead of timing out. [buildOwnedHttpClient]
  /// builds the client this transport owns when [httpClient] is null, and again each time
  /// [reconnectEventsSocket] replaces it. `blobTimeout` is how long a blob request may stay
  /// unanswered.
  OcptRelayRemoteStorage({
    required super.logger,
    required this.relayBaseUri,
    required this.projectId,
    required this.token,
    this.enrolmentSecret,
    http.Client? httpClient,
    http.Client Function()? buildOwnedHttpClient,
    OcptWebSocketConnector? webSocketConnector,
    this.reconnectDelay = const Duration(seconds: 2),
    this._blobTimeout = defaultBlobTimeout,
  }) : _socketWanted = false,
       _buildOwnedHttpClient = buildOwnedHttpClient ?? (() => IOClient(buildDefaultHttpClient())),
       _httpClient =
           httpClient ?? (buildOwnedHttpClient ?? () => IOClient(buildDefaultHttpClient()))(),
       _ownsHttpClient = httpClient == null,
       // A bearer header on a WebSocket handshake is only possible because the default connector
       // below is `IOWebSocketChannel` (`dart:io`), which forwards arbitrary headers to
       // `WebSocket.connect` — the `dart:html` implementation this package also ships has no way
       // to set request headers at all, so this default only ever works on desktop/mobile, which
       // is the only place this transport runs.
       _webSocketConnector =
           webSocketConnector ??
           ((uri) => IOWebSocketChannel.connect(
             uri,
             headers: {_authorizationHeader: 'Bearer $token'},
             connectTimeout: connectionTimeout,
           ));

  /// Post [envelope] to the relay's changesets route, creating the project with the enrolment
  /// secret
  /// when there is one, and answer with the sequence number the relay assigned.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) => _guarded(() async {
    final response = await _httpClient.post(
      _changesetsUri(),
      headers: _jsonHeaders(includeEnrolmentSecret: true),
      body: jsonEncode(envelope.toJson()),
    );
    final rejection = _rejectionOf(response);
    if (rejection != null) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: rejection);
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;

    return ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: OcptSequenceNumber.fromJson(json[_sequenceKey] as int),
    );
  });

  /// Get the changesets the relay holds after [cursor], through its changesets route.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) => _guarded(() async {
    final response = await _httpClient.get(
      _changesetsUri().replace(queryParameters: {_sinceParam: cursor.value.toString()}),
      headers: _authHeaders(),
    );
    final rejection = _rejectionOf(response);
    if (rejection != null) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: rejection);
    }
    return ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: await OcptRelayCodecOps.readLog(response.bodyBytes),
    );
  });

  /// Post [descriptor] and [bytes] to the relay's snapshot route.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) => _guarded<Object>(() async {
    final response = await _httpClient.post(
      _snapshotUri(),
      headers: _jsonHeaders(),
      body: await OcptRelayCodecOps.writeSnapshot(descriptor.toJson(), bytes),
    );
    final rejection = _rejectionOf(response);
    if (rejection != null) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: rejection);
    }

    return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
  });

  /// Put [changeset]'s envelope to the route of the changeset at its sequence number. A relay
  /// that has no such route answers [OcptRemoteStorageStatus.unsupported].
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) => _guarded<Object>(() async {
    final response = await _httpClient.put(
      _projectUri('changesets/${changeset.sequenceNumber.value}'),
      headers: _jsonHeaders(),
      body: jsonEncode(
        OcptChangesetReplacement(
          envelope: changeset.envelope,
          replacedDigest: replacedDigest,
        ).toJson(),
      ),
    );

    return _historyRefusalOf(response) ??
        const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
  });

  /// Get the project's mark from the relay's history mark route.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() => _guarded(() async {
    final response = await _httpClient.get(_historyMarkUri(), headers: _authHeaders());
    final refusal = _historyRefusalOf<String>(response);
    if (refusal != null) {
      return refusal;
    }

    return ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: OcptHistoryMark.fromJson(jsonDecode(response.body) as Map<String, dynamic>).mark,
    );
  });

  /// Put [mark] to the relay's history mark route.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) =>
      _guarded<Object>(() async {
        final response = await _httpClient.put(
          _historyMarkUri(),
          headers: _jsonHeaders(),
          body: jsonEncode(OcptHistoryMark(mark).toJson()),
        );

        return _historyRefusalOf(response) ??
            const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
      });

  /// Put [bytes] to the relay's blob route as the blob [blobId].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) =>
      _guardedBlob<Object>(() async {
        final response = await _httpClient.put(
          _projectUri('blobs/$blobId'),
          headers: {..._authHeaders(), _contentTypeHeader: _contentTypeOctetStream},
          body: bytes,
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return const ResultWithStatus(status: OcptBlobStatus.ok);
        }

        return _blobRefusalOf(response);
      });

  /// Get the blob [blobId] from the relay's blob route.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) => _guardedBlob(
    () async {
      final response = await _httpClient.get(_projectUri('blobs/$blobId'), headers: _authHeaders());
      if (response.statusCode == 200) {
        return ResultWithStatus(status: OcptBlobStatus.ok, value: response.bodyBytes);
      }

      return _blobRefusalOf(response);
    },
  );

  /// Ask the relay's blob route whether it holds the blob [blobId], without its bytes.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) =>
      _guardedBlob<Object>(() async {
        final response = await _httpClient.head(
          _projectUri('blobs/$blobId'),
          headers: _authHeaders(),
        );
        if (response.statusCode == 200) {
          return const ResultWithStatus(status: OcptBlobStatus.ok);
        }

        return _blobRefusalOf(response);
      });

  /// Get the ids of the blobs the relay holds, from its blobs route.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() => _guardedBlob(() async {
    final response = await _httpClient.get(_projectUri('blobs'), headers: _authHeaders());
    if (response.statusCode != 200) {
      return _blobRefusalOf(response);
    }

    return ResultWithStatus(
      status: OcptBlobStatus.ok,
      value: (jsonDecode(response.body) as List<dynamic>).cast<String>(),
    );
  });

  /// Delete the blob [blobId] through the relay's blob route. A relay that has no such route
  /// answers [OcptBlobStatus.unsupported].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) =>
      _guardedBlob<Object>(() async {
        final response = await _httpClient.delete(
          _projectUri('blobs/$blobId'),
          headers: _authHeaders(),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return const ResultWithStatus(status: OcptBlobStatus.ok);
        }

        return _blobRefusalOf(response);
      });

  /// Write [opaquePayload] to the `events` socket for the relay to rebroadcast to this project's
  /// other subscribers (`OcptRelayServer._rebroadcastToPeers`).
  ///
  /// Silently dropped, never thrown, when the socket is not currently connected — disconnected or
  /// not yet opened because nothing is listening to [newWorkStream] or [presenceStream] — exactly
  /// as [OcptRemoteStorage.sendPresence]'s own contract asks: the next heartbeat call carries
  /// current state again once the socket comes back.
  @override
  void sendPresence(String opaquePayload) {
    _activeSocket?.sink.add(opaquePayload);
  }

  /// Get the relay's latest snapshot, or an answer without value when it has none (a 404).
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() => _guarded(() async {
    final response = await _httpClient.get(_snapshotUri(), headers: _authHeaders());
    if (response.statusCode == 404) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
    }
    final rejection = _rejectionOf(response);
    if (rejection != null) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: rejection);
    }
    return ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: await OcptRelayCodecOps.readSnapshot(response.bodyBytes),
    );
  });

  /// Drop the `events` socket, whatever state it is believed to be in, and open a new one at once.
  ///
  /// A socket that was open while the device slept is often half-open once it wakes: the stream
  /// never reports it gone, yet nothing reaches it. This cancels the pending reconnection, if any,
  /// and the socket's own subscription before it connects again, so the old socket reporting its
  /// end late schedules no second reconnection. Leaves the socket alone while no stream has a
  /// listener.
  ///
  /// The HTTP client this transport owns is replaced too, listener or not, the old one closed by
  /// force: after a sleep a request may sit on a pooled connection the network has dropped, and
  /// would hang the sync that follows. A client handed in is left alone, since its owner decides
  /// about it.
  void reconnectEventsSocket() {
    if (_ownsHttpClient) {
      final stale = _httpClient;
      _httpClient = _buildOwnedHttpClient();
      final cut = _requestsInFlight.toList();
      _requestsInFlight.clear();
      for (final request in cut) {
        request.completeError(const _OcptRequestCutException());
      }
      stale.close();
    }

    if (!_socketWanted) {
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    final subscription = _activeSocketSubscription;
    final socket = _activeSocket;
    _activeSocketSubscription = null;
    _activeSocket = null;
    unawaited(subscription?.cancel());
    unawaited(socket?.sink.close());
    _connectEventsSocket();
  }

  /// Mark the `events` socket as wanted and open it, unless it is open or waiting to reconnect.
  void _startWatchingEvents() {
    _socketWanted = true;
    if (_activeSocket != null || _reconnectTimer != null) {
      // Already connected, or already waiting on a scheduled reconnect: the other stream's
      // listener started this, and a second connection attempt would only leak a socket.
      return;
    }
    _connectEventsSocket();
  }

  /// Tear down the socket once neither [newWorkStream] nor [presenceStream] has a listener left —
  /// called from each controller's `onCancel` and from [dispose], which forces it regardless of
  /// listeners since the transport itself is going away.
  void _stopWatchingEvents() {
    if ((_newWorkController?.hasListener ?? false) || (_presenceController?.hasListener ?? false)) {
      return;
    }
    _socketWanted = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    unawaited(_activeSocketSubscription?.cancel());
    _activeSocketSubscription = null;
    unawaited(_activeSocket?.sink.close());
    _activeSocket = null;
  }

  /// Open the `events` socket and route its frames, scheduling a reconnection when it cannot be
  /// opened.
  void _connectEventsSocket() {
    if (!_socketWanted) {
      return;
    }

    WebSocketChannel? opened;
    try {
      opened = _webSocketConnector(_eventsUri());
    } on Object catch (error, stackTrace) {
      // The error of a failed connection names the relay's address, which is not logged.
      logger.w(
        'The relay events socket could not be opened, retrying: ${error.runtimeType}',
        null,
        stackTrace,
      );
      _scheduleReconnect();
    }

    if (opened == null) {
      return;
    }

    final socket = opened;
    _activeSocket = socket;
    _activeSocketSubscription = socket.stream.listen(
      _routeIncomingFrame,
      onDone: () => _handleEventsSocketDown(socket),
      onError: (Object _) => _handleEventsSocketDown(socket),
      cancelOnError: true,
    );
  }

  /// Route one inbound `events` frame: the literal [_newWorkFrame] ping to [newWorkStream], and
  /// every other text frame — a peer's opaque presence payload — to [presenceStream]. Never
  /// inspects a non-ping frame beyond telling it apart from the ping itself; a non-text frame (the
  /// relay never sends one) is dropped rather than routed anywhere.
  void _routeIncomingFrame(Object? frame) {
    if (frame == _newWorkFrame) {
      _newWorkController?.add(null);

      return;
    }
    if (frame is String) {
      _presenceController?.add(frame);
    }
  }

  /// React to [socket] going down (from either end): reconnects only when [socket] is still the
  /// transport's active one — a socket superseded by [_stopWatchingEvents] or a fresh
  /// [_connectEventsSocket] call reports its own demise here too late to matter, and must not
  /// schedule a second, redundant reconnect.
  void _handleEventsSocketDown(WebSocketChannel socket) {
    if (!identical(_activeSocket, socket)) {
      return;
    }
    _activeSocket = null;
    _activeSocketSubscription = null;
    logger.d('The relay events socket went down, reconnecting');
    _scheduleReconnect();
  }

  /// Reconnect the `events` socket after [reconnectDelay], when it is still wanted.
  void _scheduleReconnect() {
    if (!_socketWanted) {
      return;
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(reconnectDelay, _connectEventsSocket);
  }

  /// Get the URI of the project's changesets route.
  Uri _changesetsUri() => _projectUri('changesets');

  /// Get the URI of the project's history mark route.
  Uri _historyMarkUri() => _projectUri('history-mark');

  /// Get the URI of the project's snapshot route.
  Uri _snapshotUri() => _projectUri('snapshot');

  /// Get the URI of the project's `events` route, with the `ws` or `wss` scheme.
  Uri _eventsUri() {
    final httpUri = _projectUri('events');

    return httpUri.replace(scheme: httpUri.scheme == 'https' ? 'wss' : 'ws');
  }

  /// Build `<relayBaseUri>/projects/<projectId>/<suffix>`, joining paths explicitly rather than
  /// through [Uri.resolve] — which would silently drop [relayBaseUri]'s last path segment when it
  /// does not already end in `/`.
  Uri _projectUri(String suffix) {
    final basePath = relayBaseUri.path.endsWith('/')
        ? relayBaseUri.path.substring(0, relayBaseUri.path.length - 1)
        : relayBaseUri.path;

    return relayBaseUri.replace(path: '$basePath/projects/$projectId/$suffix');
  }

  /// Get the headers that authenticate a request, with the enrolment secret when asked and known.
  Map<String, String> _authHeaders({bool includeEnrolmentSecret = false}) => {
    _authorizationHeader: 'Bearer $token',
    if (includeEnrolmentSecret && enrolmentSecret != null) _enrolmentSecretHeader: enrolmentSecret!,
  };

  /// Get the authentication headers plus the JSON content type.
  Map<String, String> _jsonHeaders({bool includeEnrolmentSecret = false}) => {
    ..._authHeaders(includeEnrolmentSecret: includeEnrolmentSecret),
    _contentTypeHeader: _contentTypeJson,
  };

  /// Run [call], answering [OcptRemoteStorageStatus.unreachable] with the failure it caught when
  /// it throws anything at all.
  ///
  /// This is the boundary with `package:http` and `dart:convert`, whose errors (a refused
  /// connection, a body that is not the JSON it should be, the protocol package rejecting a
  /// malformed wire value) are all the same thing to a caller: the relay could not be heard. The
  /// error is kept rather than logged here, for the caller that decides what it means.
  Future<ResultWithStatus<OcptRemoteStorageStatus, T>> _guarded<T>(
    Future<ResultWithStatus<OcptRemoteStorageStatus, T>> Function() call,
  ) async {
    ResultWithStatus<OcptRemoteStorageStatus, T> result;
    try {
      result = await _untilRetired(call());
    } catch (error, stackTrace) {
      result = ResultWithStatus(
        status: OcptRemoteStorageStatus.unreachable,
        extraInfo: OcptSyncTransportFailure(error: error, stackTrace: stackTrace),
      );
    }

    return result;
  }

  /// Wait for [request], sent with the current client, or fail as soon as that client is retired or
  /// [limit] has passed, when one is given. What the abandoned request answers or throws later is
  /// ignored.
  Future<R> _untilRetired<R>(Future<R> request, {Duration? limit}) async {
    final waiting = Completer<R>();
    _requestsInFlight.add(waiting);
    unawaited(
      request.then<void>(
        (answer) {
          if (_requestsInFlight.remove(waiting)) {
            waiting.complete(answer);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (_requestsInFlight.remove(waiting)) {
            waiting.completeError(error, stackTrace);
          }
        },
      ),
    );

    try {
      return await (limit == null ? waiting.future : waiting.future.timeout(limit));
    } finally {
      _requestsInFlight.remove(waiting);
    }
  }

  /// Run [call], answering [OcptBlobStatus.unreachable] with the failure it caught when it throws
  /// anything at all, as [_guarded] does for the changeset calls.
  Future<ResultWithStatus<OcptBlobStatus, T>> _guardedBlob<T>(
    Future<ResultWithStatus<OcptBlobStatus, T>> Function() call,
  ) async {
    ResultWithStatus<OcptBlobStatus, T> result;
    try {
      result = await _untilRetired(call(), limit: _blobTimeout);
    } catch (error, stackTrace) {
      result = ResultWithStatus(
        status: OcptBlobStatus.unreachable,
        extraInfo: OcptSyncTransportFailure(error: error, stackTrace: stackTrace),
      );
    }

    return result;
  }

  /// Get what a non-2xx [response] of a blob route means.
  ///
  /// A `413` and a `507` are the two refusals of an upload. A `404` is told apart three ways: the
  /// `unknownBlob` of a relay that knows blobs and does not hold this one (in the body, or, for a
  /// `HEAD`, in the [_errorHeader]); a relay that has no blob route at all, whose router answers a
  /// `404` that is none of this relay's own errors, no body of ours and no header, which is
  /// [OcptBlobStatus.unsupported]; and any other sync error, the `unknownProject` of a project the
  /// relay never heard of, which is a rejection.
  ResultWithStatus<OcptBlobStatus, T> _blobRefusalOf<T>(http.Response response) {
    if (response.statusCode == 413) {
      return const ResultWithStatus(status: OcptBlobStatus.payloadTooLarge);
    }
    if (response.statusCode == 507) {
      return const ResultWithStatus(status: OcptBlobStatus.quotaExceeded);
    }

    final headerCode = response.headers[_errorHeader];
    final bodyError = _syncErrorOrNull(response);
    final code = bodyError?.code.name ?? headerCode;
    if (response.statusCode == 404 && code == OcptSyncErrorCode.unknownBlob.name) {
      return const ResultWithStatus(status: OcptBlobStatus.unknownBlob);
    }
    if (response.statusCode == 404 && code == null) {
      return const ResultWithStatus(status: OcptBlobStatus.unsupported);
    }

    return ResultWithStatus(
      status: OcptBlobStatus.rejected,
      extraInfo:
          bodyError ??
          OcptSyncError(
            code: OcptSyncErrorCode.values.firstWhere(
              (candidate) => candidate.name == code,
              orElse: () => OcptSyncErrorCode.malformed,
            ),
            message: 'the relay refused the call with HTTP ${response.statusCode}',
          ),
    );
  }

  /// Get what a non-2xx [response] of a history route means, or null when it is a 2xx: a `404`
  /// that carries none of this relay's own errors comes from a relay with no such route, any other
  /// refusal is a rejection.
  ResultWithStatus<OcptRemoteStorageStatus, T>? _historyRefusalOf<T>(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return null;
    }

    final error = _syncErrorOrNull(response);
    if (response.statusCode == 404 && error == null) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.unsupported);
    }

    // A server error with none of ours is a proxy, or the relay failing: nothing was refused.
    if (response.statusCode >= 500 && error == null) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable);
    }
    if (response.statusCode == 409 && error?.code == OcptSyncErrorCode.changesetContentMismatch) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.outdated);
    }

    return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: error);
  }

  /// Get the [OcptSyncError] [response]'s body is, or null when it is not one.
  OcptSyncError? _syncErrorOrNull(http.Response response) {
    OcptSyncError? error;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        error = OcptSyncError.fromJson(decoded);
      }
    } on FormatException {
      error = null;
    } on OcptSyncMalformedDataError {
      error = null;
    }

    return error;
  }

  /// Get the [OcptSyncError] [response]'s body decodes to when [response] is not a 2xx, or null
  /// when it
  /// is one.
  OcptSyncError? _rejectionOf(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return null;
    }

    return OcptSyncError.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Build the [HttpClient] a transport with no injected [http.Client] talks through: the
  /// platform's own, which gives up connecting after [connectionTimeout] instead of the operating
  /// system's.
  @visibleForTesting
  static HttpClient buildDefaultHttpClient() => HttpClient()..connectionTimeout = connectionTimeout;

  /// Release every resource this transport holds: tears down the `events` WebSocket and its
  /// pending reconnect timer exactly as unsubscribing from [newWorkStream] and [presenceStream]
  /// would, closes both streams' own broadcast controllers, and — only when this transport created
  /// its own [http.Client] rather than being handed one — closes that client too.
  ///
  /// [OcptRemoteStorage] declares no disposal method of its own (a folder-backed transport holds
  /// nothing that needs releasing), so a caller pairing a project with a relay owns calling this
  /// once it is done with the transport, exactly as it would for any other object it constructed
  /// with its own resources.
  void dispose() {
    _stopWatchingEvents();
    unawaited(_newWorkController?.close());
    _newWorkController = null;
    unawaited(_presenceController?.close());
    _presenceController = null;
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}

/// What a request fails with when the client it was sent with is retired before it answered.
class _OcptRequestCutException implements Exception {
  /// Class constructor
  const _OcptRequestCutException();
}
