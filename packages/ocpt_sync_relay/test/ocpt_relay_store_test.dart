// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:test/test.dart';

/// Build an envelope with [changesetId] and [lamport], from a fixed device.
OcptChangesetEnvelope _envelope(String changesetId, {int lamport = 1}) => OcptChangesetEnvelope(
  changesetId: changesetId,
  originDeviceId: 'device-1',
  lamport: lamport,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList([1, 2, 3]),
);

/// A snapshot descriptor over [bytes], with a real digest computed over them — the store treats
/// the digest as opaque, but a realistic one keeps these tests honest about what a caller passes.
OcptSnapshotDescriptor _descriptor({
  required String snapshotId,
  required OcptSequenceNumber sequenceUpTo,
  required Uint8List bytes,
}) => OcptSnapshotDescriptor(
  snapshotId: snapshotId,
  sequenceUpTo: sequenceUpTo,
  byteLength: bytes.length,
  contentDigest: sha256.convert(bytes).toString(),
);

/// Run the tests of [OcptRelayStore].
void main() {
  group('OcptRelayStore', () {
    late OcptRelayStore store;

    setUp(() => store = OcptRelayStore(':memory:'));
    tearDown(() => store.close());

    test('a changeset appended is read back by readSince(zero)', () {
      final envelope = _envelope('changeset-1');

      final sequence = store.append('project-1', envelope);
      final stored = store.readSince('project-1', OcptSequenceNumber.zero);

      expect(sequence, const OcptSequenceNumber(1));
      expect(stored, [OcptStoredChangeset(sequenceNumber: sequence, envelope: envelope)]);
    });

    test('sequence numbers strictly increase across several appends', () {
      final first = store.append('project-1', _envelope('changeset-1'));
      final second = store.append('project-1', _envelope('changeset-2'));
      final third = store.append('project-1', _envelope('changeset-3'));

      expect(first, const OcptSequenceNumber(1));
      expect(second, const OcptSequenceNumber(2));
      expect(third, const OcptSequenceNumber(3));
      expect(first < second, isTrue);
      expect(second < third, isTrue);
    });

    test('readSince at the last position returns empty', () {
      final last = store.append('project-1', _envelope('changeset-1'));

      final stored = store.readSince('project-1', last);

      expect(stored, isEmpty);
    });

    test('two different projectIds keep independent sequences', () {
      final firstOfA = store.append('project-a', _envelope('a-1'));
      final firstOfB = store.append('project-b', _envelope('b-1'));
      final secondOfA = store.append('project-a', _envelope('a-2'));

      expect(firstOfA, const OcptSequenceNumber(1));
      expect(firstOfB, const OcptSequenceNumber(1));
      expect(secondOfA, const OcptSequenceNumber(2));

      final sinceZeroOnA = store.readSince('project-a', OcptSequenceNumber.zero);
      final sinceZeroOnB = store.readSince('project-b', OcptSequenceNumber.zero);

      expect(sinceZeroOnA.map((changeset) => changeset.envelope.changesetId), ['a-1', 'a-2']);
      expect(sinceZeroOnB.map((changeset) => changeset.envelope.changesetId), ['b-1']);
    });

    test('readSince returns the tail of the log, oldest first', () {
      store.append('project-1', _envelope('changeset-1'));
      store.append('project-1', _envelope('changeset-2'));
      store.append('project-1', _envelope('changeset-3'));

      final stored = store.readSince('project-1', const OcptSequenceNumber(1));

      expect(stored.map((changeset) => changeset.envelope.changesetId), [
        'changeset-2',
        'changeset-3',
      ]);
    });

    test('appending the same changesetId twice is idempotent', () {
      final envelope = _envelope('changeset-1');

      final first = store.append('project-1', envelope);
      final second = store.append('project-1', envelope);

      expect(first, second);
      final stored = store.readSince('project-1', OcptSequenceNumber.zero);
      expect(stored, [OcptStoredChangeset(sequenceNumber: first, envelope: envelope)]);
    });

    test('appending envelopes with different changesetIds appends both', () {
      final first = store.append('project-1', _envelope('changeset-1'));
      final second = store.append('project-1', _envelope('changeset-2'));

      expect(first, const OcptSequenceNumber(1));
      expect(second, const OcptSequenceNumber(2));
      final stored = store.readSince('project-1', OcptSequenceNumber.zero);
      expect(stored.map((changeset) => changeset.envelope.changesetId), [
        'changeset-1',
        'changeset-2',
      ]);
    });

    test('a duplicate append after other appends still returns its original sequence', () {
      final first = store.append('project-1', _envelope('changeset-1'));
      store.append('project-1', _envelope('changeset-2'));
      store.append('project-1', _envelope('changeset-3'));

      final duplicate = store.append('project-1', _envelope('changeset-1'));

      expect(duplicate, first);
      final stored = store.readSince('project-1', OcptSequenceNumber.zero);
      expect(stored.map((changeset) => changeset.envelope.changesetId), [
        'changeset-1',
        'changeset-2',
        'changeset-3',
      ]);
    });

    test('project lookup returns the stored tokenHash', () {
      store.createProject(projectId: 'project-1', tokenHash: 'hash-of-secret-token');

      final project = store.findProject('project-1');

      expect(project, isNotNull);
      expect(project!.projectId, 'project-1');
      expect(project.tokenHash, 'hash-of-secret-token');
    });

    test('an unknown project is not found', () {
      expect(store.findProject('unknown'), isNull);
    });

    test('a snapshot uploaded is fetched back, descriptor and bytes intact', () {
      final bytes = Uint8List.fromList(utf8.encode('a snapshot payload'));
      final descriptor = _descriptor(
        snapshotId: 'snapshot-1',
        sequenceUpTo: OcptSequenceNumber.zero,
        bytes: bytes,
      );

      store.uploadSnapshot('project-1', descriptor, bytes);
      final fetched = store.fetchLatestSnapshot('project-1');

      expect(fetched, isNotNull);
      expect(fetched!.$1, descriptor);
      expect(fetched.$2, bytes);
    });

    test('fetchLatestSnapshot returns null before any upload', () {
      expect(store.fetchLatestSnapshot('project-1'), isNull);
    });

    test('a second uploadSnapshot replaces the latest', () {
      final firstBytes = Uint8List.fromList(utf8.encode('first snapshot'));
      final secondBytes = Uint8List.fromList(utf8.encode('second snapshot'));
      final first = _descriptor(
        snapshotId: 'snapshot-1',
        sequenceUpTo: OcptSequenceNumber.zero,
        bytes: firstBytes,
      );
      final second = _descriptor(
        snapshotId: 'snapshot-2',
        sequenceUpTo: OcptSequenceNumber.zero,
        bytes: secondBytes,
      );

      store.uploadSnapshot('project-1', first, firstBytes);
      store.uploadSnapshot('project-1', second, secondBytes);
      final fetched = store.fetchLatestSnapshot('project-1');

      expect(fetched, isNotNull);
      expect(fetched!.$1, second);
      expect(fetched.$2, secondBytes);
    });

    /// Upload a snapshot of [content] reaching [sequenceUpTo], and tell whether it was kept.
    bool upload(
      String snapshotId,
      int sequenceUpTo,
      String content, {
      String project = 'project-1',
    }) {
      final bytes = Uint8List.fromList(utf8.encode(content));

      return store.uploadSnapshot(
        project,
        _descriptor(
          snapshotId: snapshotId,
          sequenceUpTo: OcptSequenceNumber(sequenceUpTo),
          bytes: bytes,
        ),
        bytes,
      );
    }

    test('a snapshot takes nothing out of the log', () {
      for (var i = 1; i <= 5; i++) {
        store.append('project-1', _envelope('changeset-$i'));
      }

      upload('snapshot-1', 3, 'state up to sequence 3');

      expect(store.readSince('project-1', OcptSequenceNumber.zero), hasLength(5));
    });

    test('a snapshot that stops short of the held one is dropped', () {
      expect(upload('snapshot-1', 3, 'furthest'), isTrue);

      expect(upload('snapshot-2', 2, 'short'), isFalse);

      expect(store.fetchLatestSnapshot('project-1')!.$1.snapshotId, 'snapshot-1');
    });

    test('a snapshot reaching as far as the held one replaces it', () {
      upload('snapshot-1', 3, 'first');

      expect(upload('snapshot-1', 3, 'second'), isTrue);

      expect(utf8.decode(store.fetchLatestSnapshot('project-1')!.$2), 'second');
    });

    test('a snapshot read before it is replaced stays whole', () {
      upload('snapshot-1', 1, 'first');
      final read = store.fetchLatestSnapshot('project-1')!;

      upload('snapshot-2', 2, 'second');

      expect(utf8.decode(read.$2), 'first');
    });

    test('a log an older relay emptied is numbered on from its snapshot', () {
      upload('snapshot-1', 7, 'state');

      expect(store.append('project-1', _envelope('changeset-1')), const OcptSequenceNumber(8));
    });

    test('a replacement keeps the sequence, the order and the creation date', () {
      store
        ..append('project-1', _envelope('changeset-1'))
        ..append('project-1', _envelope('changeset-2'));
      final replacement = OcptChangesetEnvelope(
        changesetId: 'changeset-1',
        originDeviceId: 'device-1',
        lamport: 1,
        createdAt: DateTime.utc(2030),
        payload: Uint8List.fromList([9]),
      );

      final outcome = store.replaceChangeset(
        'project-1',
        const OcptSequenceNumber(1),
        replacement,
        replacedDigest: OcptChangesetReplacement.digestOf(_envelope('changeset-1')),
      );

      expect(outcome, OcptRelayChangesetReplaceOutcome.replaced);
      final stored = store.readSince('project-1', OcptSequenceNumber.zero);
      expect([for (final entry in stored) entry.sequenceNumber.value], [1, 2]);
      expect(stored.first.envelope.payload, [9]);
      expect(stored.first.envelope.createdAt, DateTime.utc(2026));
      // Sent again as it first was, the changeset is still the one held.
      expect(store.append('project-1', _envelope('changeset-1')), const OcptSequenceNumber(1));
      expect(store.readSince('project-1', OcptSequenceNumber.zero), stored);
    });

    test('a replacement of nothing, or of another changeset, writes nothing', () {
      store.append('project-1', _envelope('changeset-1'));
      final held = store.readSince('project-1', OcptSequenceNumber.zero);

      expect(
        store.replaceChangeset(
          'project-1',
          const OcptSequenceNumber(2),
          _envelope('changeset-1'),
          replacedDigest: OcptChangesetReplacement.digestOf(_envelope('changeset-1')),
        ),
        OcptRelayChangesetReplaceOutcome.unknownSequence,
      );
      for (final other in [
        _envelope('changeset-2'),
        OcptChangesetEnvelope(
          changesetId: 'changeset-1',
          originDeviceId: 'device-2',
          lamport: 1,
          createdAt: DateTime.utc(2026),
          payload: Uint8List(0),
        ),
      ]) {
        expect(
          store.replaceChangeset(
            'project-1',
            const OcptSequenceNumber(1),
            other,
            replacedDigest: OcptChangesetReplacement.digestOf(_envelope('changeset-1')),
          ),
          OcptRelayChangesetReplaceOutcome.identityMismatch,
        );
      }
      expect(store.readSince('project-1', OcptSequenceNumber.zero), held);
    });

    test('a replacement made from a content no longer held writes nothing', () {
      store.append('project-1', _envelope('changeset-1'));
      OcptRelayChangesetReplaceOutcome replace(List<int> content, List<int> read) {
        OcptChangesetEnvelope holding(List<int> payload) => OcptChangesetEnvelope(
          changesetId: 'changeset-1',
          originDeviceId: 'device-1',
          lamport: 1,
          createdAt: DateTime.utc(2026),
          payload: Uint8List.fromList(payload),
        );
        return store.replaceChangeset(
          'project-1',
          const OcptSequenceNumber(1),
          holding(content),
          replacedDigest: OcptChangesetReplacement.digestOf(holding(read)),
        );
      }

      final first = _envelope('changeset-1').payload;
      expect(replace([1], first), OcptRelayChangesetReplaceOutcome.replaced);
      expect(replace([2], first), OcptRelayChangesetReplaceOutcome.contentMismatch);
      expect(store.readSince('project-1', OcptSequenceNumber.zero).single.envelope.payload, [1]);
      expect(replace([2], [1]), OcptRelayChangesetReplaceOutcome.replaced);
    });

    test('a history mark is kept per project, over the held one, until forgotten', () {
      expect(store.historyMark('project-1'), isNull);

      store
        ..saveHistoryMark('project-1', 'first')
        ..saveHistoryMark('project-1', 'second');

      expect(store.historyMark('project-1'), 'second');
      expect(store.historyMark('project-2'), isNull);
      store.saveHistoryMark('project-1', null);
      expect(store.historyMark('project-1'), isNull);
    });

    test('reconcileCursors returns zero/zero when no row has ever been saved', () {
      final cursors = store.reconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
      );

      expect(cursors.push, OcptSequenceNumber.zero);
      expect(cursors.pull, OcptSequenceNumber.zero);
    });

    test('saveReconcileCursors is read back by reconcileCursors', () {
      store.saveReconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
        push: const OcptSequenceNumber(3),
        pull: const OcptSequenceNumber(5),
      );

      final cursors = store.reconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
      );

      expect(cursors.push, const OcptSequenceNumber(3));
      expect(cursors.pull, const OcptSequenceNumber(5));
    });

    test('a second save for the same upstream/projectId overwrites the first', () {
      store.saveReconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
        push: const OcptSequenceNumber(1),
        pull: const OcptSequenceNumber(1),
      );
      store.saveReconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
        push: const OcptSequenceNumber(4),
        pull: const OcptSequenceNumber(2),
      );

      final cursors = store.reconcileCursors(
        upstream: 'https://relay.example.org/',
        projectId: 'project-1',
      );

      expect(cursors.push, const OcptSequenceNumber(4));
      expect(cursors.pull, const OcptSequenceNumber(2));
    });

    test('different upstream/projectId keys are independent', () {
      store.saveReconcileCursors(
        upstream: 'https://relay-a.example.org/',
        projectId: 'project-1',
        push: const OcptSequenceNumber(1),
        pull: const OcptSequenceNumber(2),
      );
      store.saveReconcileCursors(
        upstream: 'https://relay-b.example.org/',
        projectId: 'project-1',
        push: const OcptSequenceNumber(9),
        pull: const OcptSequenceNumber(8),
      );
      store.saveReconcileCursors(
        upstream: 'https://relay-a.example.org/',
        projectId: 'project-2',
        push: const OcptSequenceNumber(7),
        pull: const OcptSequenceNumber(6),
      );

      final onRelayAProjectOne = store.reconcileCursors(
        upstream: 'https://relay-a.example.org/',
        projectId: 'project-1',
      );
      final onRelayBProjectOne = store.reconcileCursors(
        upstream: 'https://relay-b.example.org/',
        projectId: 'project-1',
      );
      final onRelayAProjectTwo = store.reconcileCursors(
        upstream: 'https://relay-a.example.org/',
        projectId: 'project-2',
      );

      expect(onRelayAProjectOne.push, const OcptSequenceNumber(1));
      expect(onRelayAProjectOne.pull, const OcptSequenceNumber(2));
      expect(onRelayBProjectOne.push, const OcptSequenceNumber(9));
      expect(onRelayBProjectOne.pull, const OcptSequenceNumber(8));
      expect(onRelayAProjectTwo.push, const OcptSequenceNumber(7));
      expect(onRelayAProjectTwo.pull, const OcptSequenceNumber(6));
    });
  });
}
