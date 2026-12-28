// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:test/test.dart';

/// Run the tests of [OcptChangesetReplacement].
void main() {
  /// Get the digest of the envelope [json] is, `payload` being base 64 of [payload].
  String digestOf(Map<String, Object?> json) => OcptChangesetReplacement.digestOf(
    OcptChangesetEnvelope.fromJson(jsonDecode(jsonEncode(json)) as Map<String, dynamic>),
  );

  Map<String, Object?> envelope(String payload) => {
    'changesetId': 'changeset-1',
    'originDeviceId': 'device-1',
    'lamport': 1,
    'createdAt': '2026-01-01T00:00:00.000Z',
    'payload': base64Encode(utf8.encode(payload)),
    'protocolFormat': 1,
  };

  test('the digest is of the content, whatever else the envelope says', () {
    final held = envelope('content');
    final reordered = {
      for (final key in held.keys.toList().reversed) key: held[key],
      'createdAt': '2030-05-05T00:00:00.000Z',
      'addedLater': true,
    };

    expect(digestOf(reordered), digestOf(held));
    expect(digestOf(envelope('other content')), isNot(digestOf(held)));
    expect(digestOf(held), hasLength(64));
  });

  test('a replacement is read as it was written, and refused without a digest', () {
    final replacement = OcptChangesetReplacement(
      envelope: OcptChangesetEnvelope.fromJson(envelope('content')),
      replacedDigest: 'digest',
    );
    final json = jsonDecode(jsonEncode(replacement.toJson())) as Map<String, dynamic>;

    expect(OcptChangesetReplacement.fromJson(json), replacement);
    expect(
      () => OcptChangesetReplacement.fromJson(json..remove('replacedDigest')),
      throwsA(isA<OcptSyncMalformedDataError>()),
    );
  });
}
