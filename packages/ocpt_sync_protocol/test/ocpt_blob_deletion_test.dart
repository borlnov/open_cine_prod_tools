// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:test/test.dart';

/// Run the tests of [OcptBlobDeletion].
void main() {
  group('OcptBlobDeletion', () {
    final deletion = OcptBlobDeletion(
      deletionId: '0f0e0d0c-0b0a-4908-8706-050403020100',
      blobId: 'a' * 64,
    );

    test('round-trips through JSON', () {
      expect(OcptBlobDeletion.fromJson(deletion.toJson()), deletion);
    });

    test('refuses a missing field or a field of the wrong type', () {
      expect(
        () => OcptBlobDeletion.fromJson(deletion.toJson()..remove('deletionId')),
        throwsA(isA<OcptSyncMalformedDataError>()),
      );
      expect(
        () => OcptBlobDeletion.fromJson(deletion.toJson()..['blobId'] = 1),
        throwsA(isA<OcptSyncMalformedDataError>()),
      );
    });

    test('refuses a blob id that is not a digest', () {
      expect(
        () => OcptBlobDeletion.fromJson(deletion.toJson()..['blobId'] = '../escape'),
        throwsA(isA<OcptSyncMalformedDataError>()),
      );
    });
  });
}
