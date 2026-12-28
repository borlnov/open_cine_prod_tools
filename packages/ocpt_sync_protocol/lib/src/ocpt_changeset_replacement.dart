// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:ocpt_sync_protocol/src/ocpt_changeset_envelope.dart';
import 'package:ocpt_sync_protocol/src/ocpt_sync_wire_json.dart';

/// The body of the *replace a changeset* route: the [envelope] to hold, and which content it was
/// made from.
///
/// Two replicas may rewrite one changeset at the same time, each from what it read. Naming the
/// content read lets the holder of the log refuse the second, which would otherwise write back
/// what the first took out.
class OcptChangesetReplacement extends Equatable {
  /// The JSON key of `envelope`.
  static const _envelopeKey = 'envelope';

  /// The JSON key of `replacedDigest`.
  static const _replacedDigestKey = 'replacedDigest';

  /// The changeset to hold in the place of the one read.
  final OcptChangesetEnvelope envelope;

  /// The [digestOf] the changeset [envelope] was made from.
  final String replacedDigest;

  /// Create the replacement by [envelope] of the content whose digest is [replacedDigest].
  const OcptChangesetReplacement({required this.envelope, required this.replacedDigest});

  /// Get the digest of what [envelope] holds: the SHA-256 of its payload, in hexadecimal.
  ///
  /// The payload alone is what a rewrite changes. The identity is compared on its own, and the
  /// rest of the envelope takes no part: not the order of its JSON keys, nor its `createdAt`,
  /// which the holder of the log settles, nor a field a later version adds.
  static String digestOf(OcptChangesetEnvelope envelope) =>
      sha256.convert(envelope.payload).toString();

  /// Parse a replacement from the JSON object the route takes.
  ///
  /// Throws what [OcptChangesetEnvelope.fromJson] throws, and `OcptSyncMalformedDataError` when
  /// the envelope or the digest is missing or of the wrong type.
  factory OcptChangesetReplacement.fromJson(Map<String, dynamic> json) => OcptChangesetReplacement(
    envelope: OcptChangesetEnvelope.fromJson(OcptSyncWireJson.object(json, _envelopeKey)),
    replacedDigest: OcptSyncWireJson.string(json, _replacedDigestKey),
  );

  /// Serialise this replacement to the JSON object the route takes.
  Map<String, dynamic> toJson() => {
    _envelopeKey: envelope.toJson(),
    _replacedDigestKey: replacedDigest,
  };

  /// Describe this [OcptChangesetReplacement] for debugging and logging.
  @override
  String toString() => 'OcptChangesetReplacement(envelope: $envelope)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [envelope, replacedDigest];
}
