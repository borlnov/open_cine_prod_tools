// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/src/ocpt_relay_store.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart' as shelf_router;
import 'package:shelf_web_socket/shelf_web_socket.dart' as shelf_web_socket;
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// The relay's HTTP surface over an [OcptRelayStore]: the routes a replica's
/// `OcptRemoteStorage` transport speaks against, each behind a bearer-token check. This class only
/// assembles [handler] — `bin/ocpt_sync_relay.dart` is what serves it over a real socket, built on
/// `buildRelayServerFromEnvironment`.
///
/// ## Routes and their wire shapes
///
/// Every body is JSON; every opaque payload inside one is base64 text, never raw bytes, so a JSON
/// body stays JSON end to end. None of the routes below ever looks inside a changeset's own
/// payload or a snapshot's own bytes — see [OcptRelayStore]'s own doc comment for why that is the
/// whole point of this package.
///
/// - `POST /projects/<projectId>/changesets` — body is one [OcptChangesetEnvelope.toJson]. Appends
///   it, notifies that project's `events` subscribers (below), and answers `200` with
///   `{"sequence": <int>}`, the assigned [OcptSequenceNumber.value]. Idempotent on the envelope's
///   own `changesetId` ([OcptRelayStore.append]): posting the same changeset twice stores it once
///   and answers both times with the same sequence — the route a set relay re-pushing a whole
///   day's log to a prep relay every evening relies on to not duplicate it on a re-run.
/// - `GET /projects/<projectId>/changesets?since=<seq>` — `since` is required and must be a
///   non-negative integer; answers `200` with the JSON list of [OcptStoredChangeset.toJson],
///   oldest first, exactly as [OcptRelayStore.readSince] returns them.
/// - `PUT /projects/<projectId>/changesets/<sequence>` — body is one
///   [OcptChangesetReplacement.toJson], whose envelope replaces the content held under that
///   sequence number ([OcptRelayStore.replaceChangeset]). Answers `204` with an empty body, `404`
///   [OcptSyncErrorCode.unknownChangeset] when the log holds nothing there, `409`
///   [OcptSyncErrorCode.changesetMismatch] when the held changeset has another `changesetId` or
///   `originDeviceId`, `409` [OcptSyncErrorCode.changesetContentMismatch] when it no longer holds
///   the content the envelope was made from, and `400` for a body or a sequence number that cannot
///   be read. It creates no project and notifies nobody: there is nothing for anyone to read
///   again.
/// - `GET /projects/<projectId>/history-mark` — `200` with [OcptHistoryMark.toJson], the
///   project's opaque mark, which is null until one is kept.
/// - `PUT /projects/<projectId>/history-mark` — body is one [OcptHistoryMark.toJson]; keeps it
///   over the held one and answers `204`, or `400` [OcptSyncErrorCode.malformed] for a mark longer
///   than [OcptHistoryMark.maxLength]. It notifies nobody.
/// - `POST /projects/<projectId>/snapshot` — body is
///   `{"descriptor": <OcptSnapshotDescriptor.toJson()>, "bytes": "<base64>"}`. Keeps it in the
///   place of the held one unless it stops short of it ([OcptRelayStore.uploadSnapshot]),
///   notifies that project's `events` subscribers when it is kept, and answers `204` with an empty
///   body either way.
/// - `GET /projects/<projectId>/snapshot` — answers `200` with
///   `{"descriptor": <OcptSnapshotDescriptor.toJson()>, "bytes": "<base64>"}` for the project's
///   latest snapshot, or `404` when it has none yet.
/// - `GET /projects/<projectId>/events` — upgrades to a WebSocket, and is bidirectional. While
///   connected, the socket receives one opaque frame (the literal string [_newWorkPing]) every time
///   any replica appends a changeset or uploads a snapshot to `<projectId>`, including a write made
///   over a different connection to this same server process — nothing about that frame is
///   meaningful beyond its arrival, exactly as `OcptRemoteStorage.newWorkStream`'s own contract
///   says a listener should treat it: react by calling `readSince`/`fetchLatestSnapshot` again,
///   never by parsing it. Any *other* frame a subscriber sends — a peer's opaque presence payload —
///   is rebroadcast verbatim to that same project's other subscribers only, never back to the
///   sender and never to another project's subscribers; this relay only moves that frame, exactly
///   as it moves a changeset payload, and never looks inside it. The subscriber set behind this is
///   in-memory and per server process ([_eventSubscribersByProject]): fine for the one relay
///   process a project talks to, and cleared as each socket closes.
/// - `PUT /projects/<projectId>/blobs/<blobId>` — the body is the blob's **raw bytes**, not JSON.
///   `<blobId>` must be a well-formed [OcptBlobId] and the SHA-256 of the body must equal it. The
///   relay stops reading a body past [OcptRelayStore.maxBlobBytes], so an oversize upload is never
///   buffered. Answers `204` with an empty body both when it stores the blob and when the project
///   already held it (idempotent), `400` [OcptSyncErrorCode.malformed] for a malformed id or a
///   body that does not hash to it, `413` [OcptSyncErrorCode.payloadTooLarge] over the cap and
///   `507` [OcptSyncErrorCode.quotaExceeded] when the project's quota would be passed. A newly
///   stored blob notifies the project's `events` subscribers like any other new work.
/// - `GET /projects/<projectId>/blobs/<blobId>` — answers `200` with the raw bytes
///   (`application/octet-stream`), or `404` [OcptSyncErrorCode.unknownBlob].
/// - `HEAD /projects/<projectId>/blobs/<blobId>` — `200` with no body when the project holds the
///   blob, `404` with no body and an `X-Ocpt-Error: unknownBlob` header when it does not, which is
///   what tells a relay that does not hold the blob from an older one that has no such route.
/// - `DELETE /projects/<projectId>/blobs/<blobId>` — deletes the blob, gives its room back to the
///   quota and records the deletion ([OcptRelayStore.deleteBlob]). Answers `204` whether the
///   project held the blob or not, and `400` [OcptSyncErrorCode.malformed] for a malformed id. It
///   notifies nobody, and the same blob may be put again.
///
///   A `PUT` may carry `X-Ocpt-Unless-Deleted-After: <mark>`, a mark these deletion routes gave:
///   it is then `409` [OcptSyncErrorCode.deletedMeanwhile] when a delete of the blob was asked
///   since and the blob is not held.
/// - `GET /projects/<projectId>/blobs` — answers `200` with the JSON list of the blob ids the
///   project holds, as plain strings in ascending order, for reconciliation.
/// - `GET /projects/<projectId>/blob-deletions` — answers `200` with the keys `mark`, the
///   project's [OcptRelayStore.deletionMark], and `deletions`, what it has recorded, oldest first,
///   each an [OcptBlobDeletion.toJson]; for reconciliation.
/// - `POST /projects/<projectId>/blob-deletions` — body has the keys `since`, a mark this route or
///   the `GET` gave, and `deletions`, recorded by another relay. Applies them
///   ([OcptRelayStore.applyBlobDeletion]), which does nothing for an id already known, and answers
///   `200` with `mark`, the mark after them, and `deletedSince`, the ids of the blobs a delete was
///   asked for after `since` and before them. `400` [OcptSyncErrorCode.malformed] for a body that
///   is not that, deletion ids being UUIDs, and `413` [OcptSyncErrorCode.payloadTooLarge] past
///   [maxBlobDeletionsPerRequest] deletions or [maxBlobDeletionsBodyBytes] bytes.
///
/// The blob routes never look inside a blob: it is bytes under an id, whatever the app keeps in it.
///
/// A request this class refuses — a bad body, a bad token, an unknown project, or the rate limiter
/// tripping — answers with the matching HTTP status and an [OcptSyncError] JSON body
/// ([OcptSyncError.toJson]). [OcptSyncErrorCode] has no member of its own for "no snapshot yet" or
/// "too many failed attempts": both reuse the closest existing code
/// ([OcptSyncErrorCode.unknownProject] and [OcptSyncErrorCode.badToken] respectively, documented
/// again at each call site) since the HTTP status carried alongside is what a caller actually
/// branches on for those two cases.
///
/// ## Authentication
///
/// Every route requires `Authorization: Bearer <token>`. [OcptRelayStore] keeps only a sha256 hex
/// hash of each project's token ([_hashToken]); a request's token is hashed the same way and
/// compared against the stored one — a fast hash is the right tool here because the token is
/// full-entropy machine output picked by the client, not a human password to slow an attacker down
/// against.
///
/// `POST .../changesets` is the one route that may create a project: when `<projectId>` is not yet
/// known to [store] *and* the request also carries `X-Ocpt-Enrolment-Secret` equal to
/// [enrolmentSecret], it calls [OcptRelayStore.createProject] with the presented token's hash
/// before appending — the client picks both the project id and its own token. An unknown project
/// without a matching enrolment secret is refused with `404` on every route, including this one,
/// and is never created. A bad or missing bearer token against a project that does exist is
/// refused with `401`.
///
/// Every refused authentication — bad token, unknown project, missing enrolment secret — is
/// counted against its request's source by an in-memory throttle (the constructor's
/// `maxAuthFailuresPerSource`/`authFailureWindow`): once a source has failed that many times
/// within the window, every further request from it is answered `429` for the rest of the window,
/// with no work done against [store] at all. This is deliberately coarse (in-process, not
/// persisted, reset by a restart) — it is the cheapest guard against a brute-force or DoS attempt,
/// not a security boundary on its own.
class OcptRelayServer {
  /// The `X-Ocpt-Enrolment-Secret` HTTP header.
  static const _enrolmentSecretHeader = 'X-Ocpt-Enrolment-Secret';

  /// The prefix of the value of an `Authorization` header carrying a bearer token.
  static const _bearerPrefix = 'Bearer ';

  /// The query parameter `since`.
  static const _sinceParam = 'since';

  /// The JSON key of `sequence`.
  static const _sequenceKey = 'sequence';

  /// The JSON key of `descriptor`.
  static const _descriptorKey = 'descriptor';

  /// The JSON key of `bytes`.
  static const _bytesKey = 'bytes';

  /// The HTTP header making an upload conditional on no delete asked since a mark.
  static const _unlessDeletedAfterHeader = 'X-Ocpt-Unless-Deleted-After';

  /// The JSON key of `mark`.
  static const _markKey = 'mark';

  /// The JSON key of `since`.
  static const _sinceMarkKey = 'since';

  /// The JSON key of `deletions`.
  static const _deletionsKey = 'deletions';

  /// The JSON key of `deletedSince`.
  static const _deletedSinceKey = 'deletedSince';

  /// The `X-Ocpt-Error` HTTP header, naming the [OcptSyncErrorCode] of an answer that has no body.
  static const _errorHeader = 'X-Ocpt-Error';

  /// The content type of a raw blob.
  static const _contentTypeOctetStream = 'application/octet-stream';

  /// The opaque frame sent to every `events` subscriber of a project on new work. Its content is
  /// not part of the contract — a listener reacts to a frame's arrival, never to what it says —
  /// this is simply the smallest constant that does the job.
  static const _newWorkPing = 'new-work';

  /// The relay's own storage: every route is a thin HTTP wrapper around one of its methods.
  final OcptRelayStore store;

  /// The instance-wide secret a request must carry, alongside a brand-new project id, to register
  /// it (see this class's own doc comment).
  final String enrolmentSecret;

  /// An optional sink for short, domain-blind debugging lines — a project created on first
  /// append, a changeset appended (project id and its assigned sequence), a snapshot uploaded, an
  /// `events` subscriber connecting or disconnecting, and an auth rejection (401/404/429).
  ///
  /// Called with ids and counts only — never a changeset's own payload or a snapshot's own bytes,
  /// keeping this class exactly as domain-blind as every other route already is (see this class's
  /// own doc comment). Null by default, in which case none of this runs at all: this stays a
  /// behaviourally inert hook for a caller — `OcptRelayHostManager`, on the Flutter side — that
  /// wants these events surfaced in an in-app diagnostics log, never something this
  /// Flutter-free package reads or writes to on its own.
  final void Function(String message)? onEvent;

  /// The throttle over failed authentications.
  final _AuthRateLimiter _rateLimiter;

  /// The sockets currently subscribed to each project's `events` route, so a write can be
  /// broadcast to every subscriber of the project it landed in. Per server process only (see this
  /// class's own doc comment) — a project with no subscriber has no entry here at all.
  final Map<String, Set<WebSocketChannel>> _eventSubscribersByProject;

  /// Get the assembled request handler for this relay's routes: mount it under
  /// `shelf_io.serve`
  /// or any other shelf adapter that supports request hijacking, which the `events` route needs
  /// for its WebSocket upgrade.
  shelf.Handler get handler {
    final router = shelf_router.Router()
      ..post('/projects/<projectId>/changesets', _postChangesets)
      ..get('/projects/<projectId>/changesets', _getChangesets)
      ..put('/projects/<projectId>/changesets/<sequence>', _putChangeset)
      ..get('/projects/<projectId>/history-mark', _getHistoryMark)
      ..put('/projects/<projectId>/history-mark', _putHistoryMark)
      ..post('/projects/<projectId>/snapshot', _postSnapshot)
      ..get('/projects/<projectId>/snapshot', _getSnapshot)
      ..get('/projects/<projectId>/events', _getEvents)
      ..put('/projects/<projectId>/blobs/<blobId>', _putBlob)
      ..head('/projects/<projectId>/blobs/<blobId>', _headBlob)
      ..get('/projects/<projectId>/blobs/<blobId>', _getBlob)
      ..delete('/projects/<projectId>/blobs/<blobId>', _deleteBlob)
      ..get('/projects/<projectId>/blobs', _getBlobs)
      ..get('/projects/<projectId>/blob-deletions', _getBlobDeletions)
      ..post('/projects/<projectId>/blob-deletions', _postBlobDeletion);

    return router.call;
  }

  /// Create a relay server answering requests against [store], accepting [enrolmentSecret] as the
  /// only credential able to register a brand-new project.
  ///
  /// [maxAuthFailuresPerSource] and [authFailureWindow] configure the failed-authentication
  /// throttle described on this class: defaults are generous enough that ordinary traffic never
  /// trips them, and a test exercising the throttle passes a small [maxAuthFailuresPerSource] of
  /// its own so it stays independent of every other test's timing.
  OcptRelayServer({
    required this.store,
    required this.enrolmentSecret,
    int maxAuthFailuresPerSource = 20,
    Duration authFailureWindow = const Duration(minutes: 1),
    this.onEvent,
  }) : _eventSubscribersByProject = {},
       _rateLimiter = _AuthRateLimiter(
         maxFailures: maxAuthFailuresPerSource,
         window: authFailureWindow,
       );

  /// Handle `POST /projects/<projectId>/changesets`: authenticate, with the right to create the
  /// project,
  /// append the envelope sent as body and answer with its sequence number.
  Future<shelf.Response> _postChangesets(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: true);
    if (rejection != null) {
      return rejection;
    }

    // Assigned by the read below whenever no refusal was recorded.
    late final OcptChangesetEnvelope envelope;
    shelf.Response? refusal;
    try {
      envelope = OcptChangesetEnvelope.fromJson(_decodeJsonObject(await request.readAsString()));
    } on FormatException catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad changeset envelope: $error');
    } on OcptSyncMalformedDataError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, error.reason);
    } on OcptSyncUnsupportedFormatError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.unsupportedFormat, error.toString());
    }
    if (refusal != null) {
      return refusal;
    }

    final sequence = store.append(projectId, envelope);
    _notifyNewWork(projectId);
    onEvent?.call('changeset appended: project=$projectId sequence=${sequence.value}');

    return _jsonResponse(200, {_sequenceKey: sequence.value});
  }

  /// Handle `GET /projects/<projectId>/changesets`: authenticate and answer with the changesets
  /// after the
  /// `since` cursor.
  Future<shelf.Response> _getChangesets(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final sinceText = request.url.queryParameters[_sinceParam];
    final since = sinceText == null ? null : int.tryParse(sinceText);
    if (since == null || since < 0) {
      return _errorResponse(
        400,
        OcptSyncErrorCode.malformed,
        "'$_sinceParam' query parameter is required and must be a non-negative integer",
      );
    }

    final stored = store.readSince(projectId, OcptSequenceNumber(since));

    return _jsonResponse(200, [for (final changeset in stored) changeset.toJson()]);
  }

  /// Handle `PUT /projects/<projectId>/changesets/<sequence>`: authenticate and replace the
  /// content of that changeset by the envelope of the replacement sent as body.
  Future<shelf.Response> _putChangeset(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final sequence = int.tryParse(request.params['sequence']!);
    if (sequence == null || sequence <= 0) {
      return _errorResponse(400, OcptSyncErrorCode.malformed, 'bad sequence number');
    }

    // Assigned by the read below whenever no refusal was recorded. What the decoding says of the
    // body is not quoted back: this body is content somebody may be erasing.
    late final OcptChangesetReplacement replacement;
    shelf.Response? refusal;
    try {
      replacement = OcptChangesetReplacement.fromJson(
        _decodeJsonObject(await request.readAsString()),
      );
    } on FormatException {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad changeset replacement');
    } on OcptSyncMalformedDataError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, error.reason);
    } on OcptSyncUnsupportedFormatError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.unsupportedFormat, error.toString());
    }
    if (refusal != null) {
      return refusal;
    }

    switch (store.replaceChangeset(
      projectId,
      OcptSequenceNumber(sequence),
      replacement.envelope,
      replacedDigest: replacement.replacedDigest,
    )) {
      case OcptRelayChangesetReplaceOutcome.replaced:
        onEvent?.call('changeset replaced: project=$projectId sequence=$sequence');

        return shelf.Response(204);
      case OcptRelayChangesetReplaceOutcome.unknownSequence:
        return _errorResponse(
          404,
          OcptSyncErrorCode.unknownChangeset,
          'project $projectId holds no changeset $sequence',
        );
      case OcptRelayChangesetReplaceOutcome.identityMismatch:
        return _errorResponse(
          409,
          OcptSyncErrorCode.changesetMismatch,
          'changeset $sequence of project $projectId is another one',
        );
      case OcptRelayChangesetReplaceOutcome.contentMismatch:
        return _errorResponse(
          409,
          OcptSyncErrorCode.changesetContentMismatch,
          'changeset $sequence of project $projectId was replaced since it was read',
        );
    }
  }

  /// Handle `GET /projects/<projectId>/history-mark`: authenticate and answer with the project's
  /// mark.
  Future<shelf.Response> _getHistoryMark(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    return _jsonResponse(200, OcptHistoryMark(store.historyMark(projectId)).toJson());
  }

  /// Handle `PUT /projects/<projectId>/history-mark`: authenticate and keep the mark sent as body.
  Future<shelf.Response> _putHistoryMark(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    // Assigned by the read below whenever no refusal was recorded.
    late final OcptHistoryMark mark;
    shelf.Response? refusal;
    try {
      mark = OcptHistoryMark.fromJson(_decodeJsonObject(await request.readAsString()));
    } on FormatException {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad history mark');
    } on OcptSyncMalformedDataError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, error.reason);
    }
    if (refusal != null) {
      return refusal;
    }

    store.saveHistoryMark(projectId, mark.mark);

    return shelf.Response(204);
  }

  /// Handle `POST /projects/<projectId>/snapshot`: authenticate, decode the descriptor and the
  /// bytes sent
  /// as body, store them and tell the subscribers there is new work.
  Future<shelf.Response> _postSnapshot(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    // Assigned by the read below whenever no refusal was recorded.
    late final OcptSnapshotDescriptor descriptor;
    late final Uint8List bytes;
    shelf.Response? refusal;
    try {
      final json = _decodeJsonObject(await request.readAsString());
      descriptor = OcptSnapshotDescriptor.fromJson(_requireObject(json, _descriptorKey));
      bytes = base64Decode(_requireString(json, _bytesKey));
    } on FormatException catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad snapshot upload: $error');
    } on OcptSyncMalformedDataError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, error.reason);
    } on OcptSyncUnsupportedFormatError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.unsupportedFormat, error.toString());
    }
    if (refusal != null) {
      return refusal;
    }

    if (store.uploadSnapshot(projectId, descriptor, bytes)) {
      _notifyNewWork(projectId);
      onEvent?.call('snapshot uploaded: project=$projectId bytes=${bytes.length}');
    } else {
      onEvent?.call('snapshot older than the one held, dropped: project=$projectId');
    }

    return shelf.Response(204);
  }

  /// Handle `GET /projects/<projectId>/snapshot`: authenticate and answer with the latest snapshot,
  /// or
  /// with a 404 when there is none.
  Future<shelf.Response> _getSnapshot(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final latest = store.fetchLatestSnapshot(projectId);
    if (latest == null) {
      // OcptSyncErrorCode has no dedicated "nothing uploaded yet" member; this is the closest
      // existing one, and the 404 status is what a caller (`fetchLatestSnapshot` returning null)
      // actually acts on.
      return _errorResponse(
        404,
        OcptSyncErrorCode.unknownProject,
        'project $projectId has no snapshot yet',
      );
    }
    final (descriptor, bytes) = latest;

    return _jsonResponse(200, {
      _descriptorKey: descriptor.toJson(),
      _bytesKey: base64Encode(bytes),
    });
  }

  /// Handle `PUT /projects/<projectId>/blobs/<blobId>`: authenticate, read the raw body up to the
  /// store's per-blob cap, check its digest against `<blobId>` and store it.
  Future<shelf.Response> _putBlob(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final blobId = request.params['blobId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }
    if (!OcptBlobId.isValid(blobId)) {
      return _errorResponse(400, OcptSyncErrorCode.malformed, 'bad blob id');
    }

    final bytes = await _readBodyUpTo(request, store.maxBlobBytes);
    if (bytes == null) {
      return _errorResponse(
        413,
        OcptSyncErrorCode.payloadTooLarge,
        'a blob may not exceed ${store.maxBlobBytes} bytes',
      );
    }
    if (sha256.convert(bytes).toString() != blobId) {
      return _errorResponse(
        400,
        OcptSyncErrorCode.malformed,
        'the body does not hash to the blob id it was sent under',
      );
    }

    final unlessDeletedAfter = int.tryParse(request.headers[_unlessDeletedAfterHeader] ?? '');
    switch (store.putBlob(projectId, blobId, bytes, unlessDeletedAfter: unlessDeletedAfter)) {
      case OcptRelayBlobPutOutcome.stored:
        _notifyNewWork(projectId);
        onEvent?.call('blob stored: project=$projectId bytes=${bytes.length}');
      case OcptRelayBlobPutOutcome.alreadyHeld:
        break;
      case OcptRelayBlobPutOutcome.tooLarge:
        return _errorResponse(
          413,
          OcptSyncErrorCode.payloadTooLarge,
          'a blob may not exceed ${store.maxBlobBytes} bytes',
        );
      case OcptRelayBlobPutOutcome.quotaExceeded:
        onEvent?.call('blob refused, quota exceeded: project=$projectId');

        return _errorResponse(
          507,
          OcptSyncErrorCode.quotaExceeded,
          'project $projectId has no room left for blobs',
        );
      case OcptRelayBlobPutOutcome.deletedMeanwhile:
        return _errorResponse(
          409,
          OcptSyncErrorCode.deletedMeanwhile,
          'the blob was deleted while it was on its way',
        );
    }

    return shelf.Response(204);
  }

  /// Handle `GET /projects/<projectId>/blobs/<blobId>`: authenticate and answer with the blob's raw
  /// bytes, or a 404 when the project does not hold it.
  Future<shelf.Response> _getBlob(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final blobId = request.params['blobId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final bytes = OcptBlobId.isValid(blobId) ? store.getBlob(projectId, blobId) : null;
    if (bytes == null) {
      return _errorResponse(404, OcptSyncErrorCode.unknownBlob, 'no blob $blobId in $projectId');
    }

    return shelf.Response.ok(bytes, headers: {'content-type': _contentTypeOctetStream});
  }

  /// Handle `HEAD /projects/<projectId>/blobs/<blobId>`: authenticate and answer `200` or `404`
  /// with no body. Every refusal carries [_errorHeader] since it has no body to say why.
  Future<shelf.Response> _headBlob(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final blobId = request.params['blobId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      // No body on a HEAD, so the code travels in the header: a client must tell a refusal from a
      // router with no such route.
      return shelf.Response(
        rejection.statusCode,
        headers: {
          _errorHeader:
              (rejection.statusCode == 404
                      ? OcptSyncErrorCode.unknownProject
                      : OcptSyncErrorCode.badToken)
                  .name,
        },
      );
    }

    if (OcptBlobId.isValid(blobId) && store.hasBlob(projectId, blobId)) {
      return shelf.Response.ok(null);
    }

    return shelf.Response(404, headers: {_errorHeader: OcptSyncErrorCode.unknownBlob.name});
  }

  /// Handle `DELETE /projects/<projectId>/blobs/<blobId>`: authenticate and delete the blob,
  /// answering `204` whether the project held it or not.
  Future<shelf.Response> _deleteBlob(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final blobId = request.params['blobId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }
    if (!OcptBlobId.isValid(blobId)) {
      return _errorResponse(400, OcptSyncErrorCode.malformed, 'bad blob id');
    }

    if (store.deleteBlob(projectId, blobId)) {
      onEvent?.call('blob deleted: project=$projectId');
    }

    return shelf.Response(204);
  }

  /// Handle `GET /projects/<projectId>/blobs`: authenticate and answer with the ids of the blobs
  /// the project holds.
  Future<shelf.Response> _getBlobs(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    return _jsonResponse(200, store.listBlobIds(projectId));
  }

  /// Handle `GET /projects/<projectId>/blob-deletions`: authenticate and answer with the
  /// deletions the project has recorded.
  Future<shelf.Response> _getBlobDeletions(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    return _jsonResponse(200, {
      _markKey: store.deletionMark(projectId),
      _deletionsKey: [for (final deletion in store.listBlobDeletions(projectId)) deletion.toJson()],
    });
  }

  /// Handle `POST /projects/<projectId>/blob-deletions`: authenticate, apply the deletions sent as
  /// body and tell what was deleted here since the sender looked.
  Future<shelf.Response> _postBlobDeletion(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final tooLarge = _errorResponse(
      413,
      OcptSyncErrorCode.payloadTooLarge,
      'at most $maxBlobDeletionsPerRequest deletions in $maxBlobDeletionsBodyBytes bytes',
    );
    final body = await _readBodyUpTo(request, maxBlobDeletionsBodyBytes);
    if (body == null) {
      return tooLarge;
    }

    var since = 0;
    var deletions = <OcptBlobDeletion>[];
    shelf.Response? refusal;
    try {
      final json = _decodeJsonObject(utf8.decode(body));
      final sent = json[_deletionsKey];
      final sentSince = json[_sinceMarkKey];
      if (sent is! List<dynamic> || sentSince is! int) {
        refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad blob deletions');
      } else if (sent.length > maxBlobDeletionsPerRequest) {
        refusal = tooLarge;
      } else {
        since = sentSince;
        deletions = [
          for (final entry in sent)
            if (entry is Map<String, dynamic>) OcptBlobDeletion.fromJson(entry),
        ];
        if (deletions.length != sent.length ||
            deletions.any((d) => !Uuid.isValidUUID(fromString: d.deletionId))) {
          refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad blob deletion');
        }
      }
    } on FormatException catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, 'bad blob deletions: $error');
    } on OcptSyncMalformedDataError catch (error) {
      refusal = _errorResponse(400, OcptSyncErrorCode.malformed, error.reason);
    }
    if (refusal != null) {
      return refusal;
    }

    // No await from here: nothing else is asked between what is read and what is applied.
    final deletedSince = store.blobIdsDeletedAfter(projectId, since).toList();
    for (final deletion in deletions) {
      if (store.applyBlobDeletion(projectId, deletion)) {
        onEvent?.call('blob deletion applied: project=$projectId');
      }
    }

    return _jsonResponse(200, {
      _markKey: store.deletionMark(projectId),
      _deletedSinceKey: deletedSince,
    });
  }

  /// Read [request]'s body, stopping as soon as it passes [limit] bytes, and return null in that
  /// case — a declared `Content-Length` over [limit] is refused without reading anything — so an
  /// oversize upload is never held in memory beyond one chunk past the cap.
  Future<Uint8List?> _readBodyUpTo(shelf.Request request, int limit) async {
    final declared = request.contentLength;
    if (declared != null && declared > limit) {
      return null;
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      builder.add(chunk);
      if (builder.length > limit) {
        return null;
      }
    }

    return builder.takeBytes();
  }

  /// Upgrade [request] to the `events` WebSocket for `<projectId>`, behind the same bearer check
  /// every other route makes (`allowCreate: false` — a socket does not create a project). A
  /// rejected request never reaches the upgrade at all: [_authenticate] answers the ordinary HTTP
  /// status (`401`/`404`/`429`) instead, exactly as it would for any other route.
  ///
  /// Once upgraded, the socket is added to [_eventSubscribersByProject] and removed again as soon
  /// as it closes from either end. What it sends is rebroadcast to its project's other subscribers
  /// by [_subscribe] — see this class's own doc comment for the `events` route.
  Future<shelf.Response> _getEvents(shelf.Request request) async {
    final projectId = request.params['projectId']!;
    final rejection = _authenticate(request, projectId: projectId, allowCreate: false);
    if (rejection != null) {
      return rejection;
    }

    final upgrade = shelf_web_socket.webSocketHandler(
      (webSocket, _) => _subscribe(projectId, webSocket),
    );

    return upgrade(request);
  }

  /// Add [webSocket] to [projectId]'s subscriber set, rebroadcast every frame it sends to that
  /// project's other subscribers ([_rebroadcastToPeers]), and arrange for [_unsubscribe] to run
  /// the moment the connection closes, from either end.
  void _subscribe(String projectId, WebSocketChannel webSocket) {
    _eventSubscribersByProject.putIfAbsent(projectId, () => {}).add(webSocket);
    onEvent?.call('events subscriber connected: project=$projectId');
    webSocket.stream.listen(
      (frame) => _rebroadcastToPeers(projectId, sender: webSocket, frame: frame),
      onDone: () => _unsubscribe(projectId, webSocket),
      onError: (Object _) => _unsubscribe(projectId, webSocket),
      cancelOnError: true,
    );
  }

  /// Remove [webSocket] from [projectId]'s subscriber set, dropping the set entirely once it is
  /// left empty so a project nobody is watching leaves no trace in [_eventSubscribersByProject].
  void _unsubscribe(String projectId, WebSocketChannel webSocket) {
    final subscribers = _eventSubscribersByProject[projectId];
    if (subscribers == null) {
      return;
    }
    subscribers.remove(webSocket);
    onEvent?.call('events subscriber disconnected: project=$projectId');
    if (subscribers.isEmpty) {
      _eventSubscribersByProject.remove(projectId);
    }
  }

  /// Send the opaque [_newWorkPing] frame to every socket currently subscribed to [projectId]'s
  /// `events` route — called once a changeset append or a snapshot upload for that project has
  /// actually landed in [store]. A project with no subscriber does nothing.
  void _notifyNewWork(String projectId) {
    final subscribers = _eventSubscribersByProject[projectId];
    if (subscribers == null) {
      return;
    }
    for (final webSocket in List.of(subscribers)) {
      webSocket.sink.add(_newWorkPing);
    }
  }

  /// Forward [frame] — an opaque presence payload one replica sent over its own `events` socket —
  /// to every *other* subscriber of [projectId], never back to [sender] and never to another
  /// project's subscribers. Distinct from [_notifyNewWork], which is relay-generated and goes to
  /// every subscriber including whichever socket triggered it: this method only ever moves a frame
  /// a client itself sent, and never inspects it — [frame] passes through exactly as received,
  /// keeping this class domain-blind.
  void _rebroadcastToPeers(
    String projectId, {
    required WebSocketChannel sender,
    required Object? frame,
  }) {
    final subscribers = _eventSubscribersByProject[projectId];
    if (subscribers == null) {
      return;
    }
    for (final webSocket in List.of(subscribers)) {
      if (identical(webSocket, sender)) {
        continue;
      }
      webSocket.sink.add(frame);
    }
  }

  /// Authenticate [request] for [projectId], creating the project first when [allowCreate] is
  /// true and every condition in this class's own doc comment is met. Returns null when the
  /// request may proceed, or the [shelf.Response] to send instead.
  shelf.Response? _authenticate(
    shelf.Request request, {
    required String projectId,
    required bool allowCreate,
  }) {
    final source = _sourceKeyFor(request);
    if (_rateLimiter.isBlocked(source)) {
      onEvent?.call('auth rejected: project=$projectId status=429');

      return _errorResponse(
        429,
        OcptSyncErrorCode.badToken,
        'too many failed authentication attempts; try again later',
      );
    }

    final token = _bearerToken(request);
    final project = store.findProject(projectId);

    if (project == null) {
      if (allowCreate &&
          token != null &&
          request.headers[_enrolmentSecretHeader] == enrolmentSecret) {
        store.createProject(projectId: projectId, tokenHash: _hashToken(token));
        onEvent?.call('project created: project=$projectId');

        return null;
      }
      _rateLimiter.recordFailure(source);
      onEvent?.call('auth rejected: project=$projectId status=404');

      return _errorResponse(
        404,
        OcptSyncErrorCode.unknownProject,
        'no project $projectId, and no valid enrolment secret to create one',
      );
    }

    if (token == null || _hashToken(token) != project.tokenHash) {
      _rateLimiter.recordFailure(source);
      onEvent?.call('auth rejected: project=$projectId status=401');

      return _errorResponse(401, OcptSyncErrorCode.badToken, 'bad or missing bearer token');
    }

    return null;
  }

  /// Get the bearer token [request] carries, or null when it carries none (a missing header, a
  /// header
  /// not shaped as `Bearer <token>`, or an empty token).
  String? _bearerToken(shelf.Request request) {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith(_bearerPrefix)) {
      return null;
    }
    final token = header.substring(_bearerPrefix.length).trim();

    return token.isEmpty ? null : token;
  }

  /// Get a coarse "where did this request come from" key for the failed-authentication throttle:
  /// the
  /// remote address a real socket adapter (`shelf_io`) attaches to [request]'s context, falling
  /// back to a single shared key when nothing of the sort is present — as it is not when this
  /// handler is driven directly in a test, or behind an adapter that never sets it.
  String _sourceKeyFor(shelf.Request request) {
    final connectionInfo = request.context['shelf.io.connection_info'];
    if (connectionInfo is HttpConnectionInfo) {
      return connectionInfo.remoteAddress.address;
    }

    return 'unknown';
  }

  /// Get the sha256 hex digest of [token] — the only form of a bearer token [OcptRelayStore] ever
  /// stores or compares against.
  String _hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

  /// Build a response with [statusCode] and [body] encoded as JSON.
  shelf.Response _jsonResponse(int statusCode, Object body) => shelf.Response(
    statusCode,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );

  /// Build a JSON response with [statusCode] carrying an [OcptSyncError] made of [code] and
  /// [message].
  shelf.Response _errorResponse(int statusCode, OcptSyncErrorCode code, String message) =>
      _jsonResponse(statusCode, OcptSyncError(code: code, message: message).toJson());

  /// Decode [body] as JSON, throwing [OcptSyncMalformedDataError] (never a raw [TypeError]) when
  /// it parses to anything but a JSON object — mirrors what `ocpt_sync_protocol`'s own `fromJson`
  /// constructors do for a single field, one level up, for the request body as a whole.
  Map<String, dynamic> _decodeJsonObject(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const OcptSyncMalformedDataError('the request body must be a JSON object');
    }

    return decoded;
  }

  /// Read the [String] at [key] in [json], throwing [OcptSyncMalformedDataError] when it is
  /// missing or not a string.
  String _requireString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String) {
      throw OcptSyncMalformedDataError("'$key' is missing or isn't a string");
    }

    return value;
  }

  /// Read the JSON object at [key] in [json], throwing [OcptSyncMalformedDataError] when it is
  /// missing or not an object.
  Map<String, dynamic> _requireObject(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! Map<String, dynamic>) {
      throw OcptSyncMalformedDataError("'$key' is missing or isn't a JSON object");
    }

    return value;
  }
}

/// A minimal in-memory throttle over failed authentications, keyed by whatever coarse source key
/// [OcptRelayServer._sourceKeyFor] hands it. Not distributed and not persisted — a restart of the
/// relay process resets it — which is an acceptable cost for what this is meant to be: the
/// cheapest guard against a brute-force or denial-of-service attempt, not a security boundary of
/// its own.
class _AuthRateLimiter {
  /// How many failures a source may make within [window] before it is blocked.
  final int maxFailures;

  /// How long a source's failures are counted before the count starts again.
  final Duration window;

  /// The current failure window of each source.
  final Map<String, _FailureWindow> _failuresBySource;

  /// Class constructor
  _AuthRateLimiter({required this.maxFailures, required this.window}) : _failuresBySource = {};

  /// Tell whether [source] has already failed authentication [maxFailures] times or more within the
  /// current window, and every further request from it should be rejected without even looking at
  /// its credentials.
  bool isBlocked(String source) {
    final record = _failuresBySource[source];
    if (record == null) {
      return false;
    }
    if (DateTime.now().difference(record.windowStart) > window) {
      _failuresBySource.remove(source);

      return false;
    }

    return record.count >= maxFailures;
  }

  /// Record one failed authentication attempt from [source], starting a fresh window when none
  /// is open yet or the previous one has expired.
  void recordFailure(String source) {
    final now = DateTime.now();
    final record = _failuresBySource[source];
    if (record == null || now.difference(record.windowStart) > window) {
      _failuresBySource[source] = _FailureWindow(windowStart: now, count: 1);
    } else {
      record.count += 1;
    }
  }
}

/// One source's failure count within its current window, as tracked by [_AuthRateLimiter].
class _FailureWindow {
  /// When the window opened, at the first failure.
  final DateTime windowStart;

  /// How many failures happened since the window opened.
  int count;

  /// Class constructor
  _FailureWindow({required this.windowStart, required this.count});
}
