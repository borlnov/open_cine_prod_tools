// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:test/test.dart';

/// A blob id for the tests: the store keys bytes under whatever id it is given, the digest being
/// the caller's to check.
String _id(int n) => n.toRadixString(16).padLeft(64, '0');

/// Build [length] bytes.
Uint8List _bytes(int length) => Uint8List.fromList(List.filled(length, 7));

/// Run the blob tests of [OcptRelayStore].
void main() {
  group('OcptRelayStore blobs', () {
    late OcptRelayStore store;

    setUp(() => store = OcptRelayStore(':memory:', maxBlobBytes: 100, blobQuotaBytes: 250));
    tearDown(() => store.close());

    test('the defaults are 20 MiB per blob and 2 GiB per project', () {
      final defaults = OcptRelayStore(':memory:');
      addTearDown(defaults.close);

      expect(defaults.maxBlobBytes, 20 * 1024 * 1024);
      expect(defaults.blobQuotaBytes, 2 * 1024 * 1024 * 1024);
    });

    test('a blob put is read back, held and listed', () {
      final outcome = store.putBlob('project-1', _id(1), Uint8List.fromList([1, 2, 3]));

      expect(outcome, OcptRelayBlobPutOutcome.stored);
      expect(store.getBlob('project-1', _id(1)), [1, 2, 3]);
      expect(store.hasBlob('project-1', _id(1)), isTrue);
      expect(store.listBlobIds('project-1'), [_id(1)]);
    });

    test('an unknown blob is null, not held and not listed', () {
      expect(store.getBlob('project-1', _id(1)), isNull);
      expect(store.hasBlob('project-1', _id(1)), isFalse);
      expect(store.listBlobIds('project-1'), isEmpty);
    });

    test('putting a blob twice stores it once', () {
      store.putBlob('project-1', _id(1), _bytes(40));

      final second = store.putBlob('project-1', _id(1), _bytes(40));

      expect(second, OcptRelayBlobPutOutcome.alreadyHeld);
      expect(store.blobBytesUsed('project-1'), 40);
      expect(store.listBlobIds('project-1'), hasLength(1));
    });

    test('a blob over the per-blob cap is refused', () {
      final outcome = store.putBlob('project-1', _id(1), _bytes(101));

      expect(outcome, OcptRelayBlobPutOutcome.tooLarge);
      expect(store.hasBlob('project-1', _id(1)), isFalse);
    });

    test('a blob exactly at the cap is stored', () {
      expect(store.putBlob('project-1', _id(1), _bytes(100)), OcptRelayBlobPutOutcome.stored);
    });

    test('a blob that would pass the quota is refused, and one that fits is not', () {
      store.putBlob('project-1', _id(1), _bytes(100));
      store.putBlob('project-1', _id(2), _bytes(100));

      expect(store.putBlob('project-1', _id(3), _bytes(51)), OcptRelayBlobPutOutcome.quotaExceeded);
      expect(store.putBlob('project-1', _id(4), _bytes(50)), OcptRelayBlobPutOutcome.stored);
      expect(store.blobBytesUsed('project-1'), 250);
    });

    test('a blob already held is still a success when the project is at its quota', () {
      store.putBlob('project-1', _id(1), _bytes(100));
      store.putBlob('project-1', _id(2), _bytes(100));
      store.putBlob('project-1', _id(3), _bytes(50));

      expect(store.putBlob('project-1', _id(1), _bytes(100)), OcptRelayBlobPutOutcome.alreadyHeld);
    });

    test('projects are isolated: ids, bytes and quota', () {
      store.putBlob('project-1', _id(1), _bytes(100));
      store.putBlob('project-1', _id(2), _bytes(100));
      store.putBlob('project-1', _id(3), _bytes(50));

      expect(store.putBlob('project-2', _id(1), _bytes(10)), OcptRelayBlobPutOutcome.stored);
      expect(store.getBlob('project-2', _id(2)), isNull);
      expect(store.listBlobIds('project-2'), [_id(1)]);
      expect(store.blobBytesUsed('project-2'), 10);
    });

    test('ids are listed in ascending order', () {
      store.putBlob('project-1', _id(3), _bytes(1));
      store.putBlob('project-1', _id(1), _bytes(1));
      store.putBlob('project-1', _id(2), _bytes(1));

      expect(store.listBlobIds('project-1'), [_id(1), _id(2), _id(3)]);
    });
  });
}
