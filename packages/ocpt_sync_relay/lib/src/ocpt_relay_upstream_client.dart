// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/src/ocpt_relay_store.dart';

/// How an upstream relay answered one of the blob calls of [OcptRelayUpstreamClient].
///
/// A failure that is neither of these (a bad token, a server error) is not an outcome but a thrown
/// [StateError], as for every other call of the client.
enum OcptRelayBlobStatus {
  /// The call succeeded.
  ok,

  /// The relay understood the call and does not hold the blob (`unknownBlob`).
  unknownBlob,

  /// The relay does not know the route: an older relay, whose router answers `404` for it.
  /// Distinct from [unknownBlob], which only a relay that knows blobs ever sends.
  unsupported,

  /// The relay refused the upload as over its per-blob cap (`payloadTooLarge`).
  payloadTooLarge,

  /// The relay refused the upload as past the project's blob quota (`quotaExceeded`).
  quotaExceeded,

  /// The relay refused the upload, the blob having been deleted since the mark it was conditional
  /// on (`deletedMeanwhile`).
  deletedMeanwhile,
}

/// A slim, pure-Dart transport speaking some of `OcptRelayServer`'s own routes against an
/// **upstream** relay — the ones a set relay needs to reconcile a project with a prep relay (see
/// `OcptRelayReconciler`): appending a changeset, reading the tail of the log since a cursor,
/// moving blobs (put, get, has, list) and exchanging blob deletions (list, apply). Snapshot routes
/// are deliberately not spoken here — reconciliation never exchanges snapshots, see the
/// reconciler's own doc comment for why.
///
/// This class is a standalone client, not a shared implementation with the app's
/// `OcptRelayRemoteStorage` transport: the two mirror the same wire shapes
/// (`OcptRelayServer`'s own doc comment) because they talk to the same server, but this package
/// never imports app code, per this package's own domain-blindness (`OcptRelayStore`'s own doc
/// comment applies here too — this class never looks inside an envelope's payload).
class OcptRelayUpstreamClient {
  /// The `Authorization` HTTP header.
  static const _authorizationHeader = 'Authorization';

  /// The `X-Ocpt-Enrolment-Secret` HTTP header.
  static const _enrolmentSecretHeader = 'X-Ocpt-Enrolment-Secret';

  /// The `content-type` HTTP header.
  static const _contentTypeHeader = 'content-type';

  /// The content type of a JSON request body.
  static const _contentTypeJson = 'application/json';

  /// The HTTP header making an upload conditional on no delete asked since a mark.
  static const _unlessDeletedAfterHeader = 'X-Ocpt-Unless-Deleted-After';

  /// The `X-Ocpt-Error` HTTP header, naming the error code of an answer with no body.
  static const _errorHeader = 'X-Ocpt-Error';

  /// The content type of a raw blob.
  static const _contentTypeOctetStream = 'application/octet-stream';

  /// The query parameter `since`.
  static const _sinceParam = 'since';

  /// The JSON key of `sequence`.
  static const _sequenceKey = 'sequence';

  /// The upstream relay this client talks to, e.g. `https://relay.example.org/`.
  final Uri baseUri;

  /// The bearer token authenticating every request this client makes against the upstream.
  final String token;

  /// The HTTP client every request goes through.
  final http.Client _httpClient;

  /// Create a client talking to the upstream relay at [baseUri], authenticating every request
  /// with [token]. [httpClient] defaults to a fresh [http.Client] — inject one in a test to avoid
  /// a real socket, or to reuse a client already open.
  OcptRelayUpstreamClient({required this.baseUri, required this.token, http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  /// Get every changeset the upstream relay's log holds for [projectId] strictly after [cursor],
  /// oldest first — `GET <baseUri>/projects/<projectId>/changesets?since=<cursor.value>`.
  ///
  /// Throws [StateError] carrying the response's status and body when the upstream answers
  /// anything but `200` — this is operator tooling run from a terminal, so a thrown error that
  /// aborts the run with a readable message is the right behaviour, not a typed exception a caller
  /// is expected to catch and recover from.
  Future<List<OcptStoredChangeset>> readChangesetsSince(
    String projectId,
    OcptSequenceNumber cursor,
  ) async {
    final response = await _httpClient.get(
      _changesetsUri(projectId).replace(queryParameters: {_sinceParam: cursor.value.toString()}),
      headers: _authHeaders(),
    );
    _throwIfFailed(response, action: 'read changesets since $cursor for project $projectId');

    final decoded = jsonDecode(response.body) as List<dynamic>;

    return [
      for (final entry in decoded) OcptStoredChangeset.fromJson(entry as Map<String, dynamic>),
    ];
  }

  /// Append [envelope] to the upstream relay's log for [projectId] and return the sequence
  /// number it was assigned there — `POST <baseUri>/projects/<projectId>/changesets`.
  ///
  /// [enrolmentSecret] is sent as `X-Ocpt-Enrolment-Secret` only when non-null, letting the
  /// upstream create [projectId] on its first append exactly as `OcptRelayServer`'s own doc
  /// comment describes; omit it once the project is known to already exist there. Throws
  /// [StateError] as [readChangesetsSince] does when the upstream answers anything but `200`.
  Future<OcptSequenceNumber> appendChangeset(
    String projectId,
    OcptChangesetEnvelope envelope, {
    String? enrolmentSecret,
  }) async {
    final response = await _httpClient.post(
      _changesetsUri(projectId),
      headers: {
        ..._authHeaders(),
        _contentTypeHeader: _contentTypeJson,
        if (enrolmentSecret != null) _enrolmentSecretHeader: enrolmentSecret,
      },
      body: jsonEncode(envelope.toJson()),
    );
    _throwIfFailed(
      response,
      action: 'append changeset ${envelope.changesetId} for project $projectId',
    );

    final json = jsonDecode(response.body) as Map<String, dynamic>;

    return OcptSequenceNumber(json[_sequenceKey] as int);
  }

  /// Upload [bytes] as the blob [blobId] of [projectId] —
  /// `PUT <baseUri>/projects/<projectId>/blobs/<blobId>` — and tell how the upstream answered:
  /// [OcptRelayBlobStatus.ok] (also when it already
  /// held it), [OcptRelayBlobStatus.payloadTooLarge], [OcptRelayBlobStatus.quotaExceeded] or
  /// [OcptRelayBlobStatus.unsupported] for a relay that has no blob routes. Any other answer throws
  /// [StateError] as [readChangesetsSince] does.
  ///
  /// With [unlessDeletedAfter], a mark the upstream gave, the upload is refused as
  /// [OcptRelayBlobStatus.deletedMeanwhile] when a delete of the blob was asked there since.
  Future<OcptRelayBlobStatus> putBlob(
    String projectId,
    String blobId,
    Uint8List bytes, {
    int? unlessDeletedAfter,
  }) async {
    final response = await _httpClient.put(
      _blobUri(projectId, blobId),
      headers: {
        ..._authHeaders(),
        _contentTypeHeader: _contentTypeOctetStream,
        if (unlessDeletedAfter != null) _unlessDeletedAfterHeader: '$unlessDeletedAfter',
      },
      body: bytes,
    );
    if (response.statusCode == 204 || response.statusCode == 200) {
      return OcptRelayBlobStatus.ok;
    }
    final status = _refusedBlobStatus(response);
    if (status != null) {
      return status;
    }
    _throwIfFailed(response, action: 'put blob $blobId for project $projectId');

    return OcptRelayBlobStatus.ok;
  }

  /// Download the blob [blobId] of [projectId] —
  /// `GET <baseUri>/projects/<projectId>/blobs/<blobId>`
  /// — answering its bytes with [OcptRelayBlobStatus.ok], or null bytes with
  /// [OcptRelayBlobStatus.unknownBlob] / [OcptRelayBlobStatus.unsupported]. Any other answer throws
  /// [StateError].
  Future<({OcptRelayBlobStatus status, Uint8List? bytes})> getBlob(
    String projectId,
    String blobId,
  ) async {
    final response = await _httpClient.get(_blobUri(projectId, blobId), headers: _authHeaders());
    if (response.statusCode == 200) {
      return (status: OcptRelayBlobStatus.ok, bytes: response.bodyBytes);
    }
    final status = _missingBlobStatus(response);
    if (status != null) {
      return (status: status, bytes: null);
    }
    _throwIfFailed(response, action: 'get blob $blobId for project $projectId');

    return (status: OcptRelayBlobStatus.ok, bytes: response.bodyBytes);
  }

  /// Tell whether the upstream holds the blob [blobId] of [projectId] —
  /// `HEAD <baseUri>/projects/<projectId>/blobs/<blobId>` — answering [OcptRelayBlobStatus.ok],
  /// [OcptRelayBlobStatus.unknownBlob] or [OcptRelayBlobStatus.unsupported]. Any other answer
  /// throws
  /// [StateError].
  Future<OcptRelayBlobStatus> hasBlob(String projectId, String blobId) async {
    final response = await _httpClient.head(_blobUri(projectId, blobId), headers: _authHeaders());
    if (response.statusCode == 200) {
      return OcptRelayBlobStatus.ok;
    }
    final status = _missingBlobStatus(response);
    if (status != null) {
      return status;
    }
    _throwIfFailed(response, action: 'check blob $blobId for project $projectId');

    return OcptRelayBlobStatus.ok;
  }

  /// Delete the blob [blobId] of [projectId] on the upstream —
  /// `DELETE <baseUri>/projects/<projectId>/blobs/<blobId>` — answering [OcptRelayBlobStatus.ok]
  /// or [OcptRelayBlobStatus.unsupported] for a relay that cannot delete. Any other answer throws
  /// [StateError].
  Future<OcptRelayBlobStatus> deleteBlob(String projectId, String blobId) async {
    final response = await _httpClient.delete(_blobUri(projectId, blobId), headers: _authHeaders());
    if (response.statusCode == 204) {
      return OcptRelayBlobStatus.ok;
    }
    if (_isRouteNotFound(response)) {
      return OcptRelayBlobStatus.unsupported;
    }
    _throwIfFailed(response, action: 'delete blob $blobId of project $projectId');

    return OcptRelayBlobStatus.ok;
  }

  /// List the ids of the blobs the upstream holds for [projectId] —
  /// `GET <baseUri>/projects/<projectId>/blobs` — with [OcptRelayBlobStatus.ok], or an empty list
  /// with [OcptRelayBlobStatus.unsupported] for a relay that has no blob routes. Any other answer
  /// throws [StateError].
  Future<({OcptRelayBlobStatus status, List<String> blobIds})> listBlobs(String projectId) async {
    final response = await _httpClient.get(_blobsUri(projectId), headers: _authHeaders());
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as List<dynamic>;

      return (status: OcptRelayBlobStatus.ok, blobIds: decoded.cast<String>());
    }
    if (_isRouteNotFound(response)) {
      return (status: OcptRelayBlobStatus.unsupported, blobIds: const <String>[]);
    }
    _throwIfFailed(response, action: 'list blobs for project $projectId');

    return (status: OcptRelayBlobStatus.ok, blobIds: const <String>[]);
  }

  /// List the deletions the upstream has recorded for [projectId], with the mark it was at —
  /// `GET <baseUri>/projects/<projectId>/blob-deletions` — with [OcptRelayBlobStatus.ok], or with
  /// [OcptRelayBlobStatus.unsupported] for a relay that cannot delete. A project the upstream has
  /// never heard of has no deletions, at mark zero. Any other answer throws [StateError].
  Future<({OcptRelayBlobStatus status, int mark, List<OcptBlobDeletion> deletions})>
  listBlobDeletions(String projectId) async {
    final response = await _httpClient.get(_blobDeletionsUri(projectId), headers: _authHeaders());
    if (_isRouteNotFound(response)) {
      return (
        status: OcptRelayBlobStatus.unsupported,
        mark: 0,
        deletions: const <OcptBlobDeletion>[],
      );
    }
    if (response.statusCode == 404 && _errorCodeOf(response) == OcptSyncErrorCode.unknownProject) {
      return (status: OcptRelayBlobStatus.ok, mark: 0, deletions: const <OcptBlobDeletion>[]);
    }
    _throwIfFailed(response, action: 'list blob deletions for project $projectId');
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    return (
      status: OcptRelayBlobStatus.ok,
      mark: decoded['mark'] as int,
      deletions: [
        for (final entry in decoded['deletions'] as List<dynamic>)
          OcptBlobDeletion.fromJson(entry as Map<String, dynamic>),
      ],
    );
  }

  /// Have the upstream apply [deletions] to [projectId] —
  /// `POST <baseUri>/projects/<projectId>/blob-deletions`, in requests of at most
  /// [maxBlobDeletionsPerRequest] — and tell the mark it is at afterwards and the blobs a delete
  /// was asked for there after the mark [since], these deletions apart. One request is sent even
  /// when [deletions] is empty, to learn both. Answers [OcptRelayBlobStatus.unsupported] for a
  /// relay that cannot delete; any other failure throws [StateError].
  Future<({OcptRelayBlobStatus status, int mark, Set<String> deletedSince})> applyBlobDeletions(
    String projectId,
    List<OcptBlobDeletion> deletions, {
    required int since,
  }) async {
    var mark = since;
    final deletedSince = <String>{};
    var start = 0;
    do {
      final batch = deletions.skip(start).take(maxBlobDeletionsPerRequest);
      final response = await _httpClient.post(
        _blobDeletionsUri(projectId),
        headers: {..._authHeaders(), _contentTypeHeader: _contentTypeJson},
        body: jsonEncode({
          'since': mark,
          'deletions': [for (final deletion in batch) deletion.toJson()],
        }),
      );
      if (_isRouteNotFound(response)) {
        return (status: OcptRelayBlobStatus.unsupported, mark: mark, deletedSince: deletedSince);
      }
      _throwIfFailed(response, action: 'apply blob deletions to project $projectId');
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      mark = decoded['mark'] as int;
      deletedSince.addAll((decoded['deletedSince'] as List<dynamic>).cast<String>());
      start += maxBlobDeletionsPerRequest;
    } while (start < deletions.length);

    return (status: OcptRelayBlobStatus.ok, mark: mark, deletedSince: deletedSince);
  }

  /// Get the status a `404`, `409`, `413` or `507` answer to an upload means, or null for any other
  /// answer.
  OcptRelayBlobStatus? _refusedBlobStatus(http.Response response) {
    switch (response.statusCode) {
      // Only the relay's own refusal: a proxy's conflict must not delete the copy held here.
      case 409 when _errorCodeOf(response) == OcptSyncErrorCode.deletedMeanwhile:
        return OcptRelayBlobStatus.deletedMeanwhile;
      case 413:
        return OcptRelayBlobStatus.payloadTooLarge;
      case 507:
        return OcptRelayBlobStatus.quotaExceeded;
      default:
        return _isRouteNotFound(response) ? OcptRelayBlobStatus.unsupported : null;
    }
  }

  /// Get the status a `404` answer to a download or a check means —
  /// [OcptRelayBlobStatus.unknownBlob]
  /// from a relay that knows blobs, [OcptRelayBlobStatus.unsupported] from one that does not — or
  /// null when [response] is not a `404` of either kind.
  OcptRelayBlobStatus? _missingBlobStatus(http.Response response) {
    if (response.statusCode != 404) {
      return null;
    }

    return _isUnknownBlob(response)
        ? OcptRelayBlobStatus.unknownBlob
        : _isRouteNotFound(response)
        ? OcptRelayBlobStatus.unsupported
        : null;
  }

  /// Tell whether [response] is the `404` of a relay that knows blob routes and does not hold the
  /// blob: a JSON [OcptSyncError] of code `unknownBlob`, or — for a `HEAD`, which has no body —
  /// the [_errorHeader] naming it.
  bool _isUnknownBlob(http.Response response) {
    if (response.statusCode != 404) {
      return false;
    }
    if (response.headers[_errorHeader.toLowerCase()] == OcptSyncErrorCode.unknownBlob.name) {
      return true;
    }

    return _errorCodeOf(response) == OcptSyncErrorCode.unknownBlob;
  }

  /// Tell whether [response] is a `404` that is none of the errors this relay's own routes send: no
  /// [OcptSyncError] body and no [_errorHeader], which is how a router with no such route answers —
  /// an older relay. A `404` carrying `unknownProject` is a real answer and is not this.
  bool _isRouteNotFound(http.Response response) =>
      response.statusCode == 404 &&
      _errorCodeOf(response) == null &&
      !response.headers.containsKey(_errorHeader.toLowerCase());

  /// Get the [OcptSyncErrorCode] [response]'s body carries, or null when it is not an
  /// [OcptSyncError] document.
  OcptSyncErrorCode? _errorCodeOf(http.Response response) {
    OcptSyncErrorCode? code;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        code = OcptSyncError.fromJson(decoded).code;
      }
    } on FormatException {
      code = null;
    } on OcptSyncMalformedDataError {
      code = null;
    }

    return code;
  }

  /// Build `<baseUri>/projects/<projectId>/blob-deletions`, joined like [_changesetsUri].
  Uri _blobDeletionsUri(String projectId) => _projectUri(projectId, 'blob-deletions');

  /// Build `<baseUri>/projects/<projectId>/blobs`, joined like [_changesetsUri].
  Uri _blobsUri(String projectId) => _projectUri(projectId, 'blobs');

  /// Build `<baseUri>/projects/<projectId>/blobs/<blobId>`.
  Uri _blobUri(String projectId, String blobId) => _projectUri(projectId, 'blobs/$blobId');

  /// Build `<baseUri>/projects/<projectId>/changesets`, joining paths explicitly rather than
  /// through [Uri.resolve] — which would silently drop [baseUri]'s last path segment when it does
  /// not already end in `/` — mirroring the app's `OcptRelayRemoteStorage._projectUri`.
  Uri _changesetsUri(String projectId) => _projectUri(projectId, 'changesets');

  /// Build `<baseUri>/projects/<projectId>/<suffix>`, joining paths as [_changesetsUri] says.
  Uri _projectUri(String projectId, String suffix) {
    final basePath = baseUri.path.endsWith('/')
        ? baseUri.path.substring(0, baseUri.path.length - 1)
        : baseUri.path;

    return baseUri.replace(path: '$basePath/projects/$projectId/$suffix');
  }

  /// Get the headers that authenticate a request with the bearer token.
  Map<String, String> _authHeaders() => {_authorizationHeader: 'Bearer $token'};

  /// Throw a [StateError] describing [action], [response]'s status code and its body when
  /// [response] is not a `200`.
  void _throwIfFailed(http.Response response, {required String action}) {
    if (response.statusCode == 200) {
      return;
    }
    throw StateError(
      'failed to $action against $baseUri: HTTP ${response.statusCode} — ${response.body}',
    );
  }

  /// Close the underlying [http.Client]. Call this once this client is no longer needed.
  void close() => _httpClient.close();
}
