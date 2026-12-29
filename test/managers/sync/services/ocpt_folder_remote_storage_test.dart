// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

/// Builds a changeset envelope distinguishable from any other only by [suffix], so a test can
/// assert which one came back without caring about the rest of its fields.
OcptChangesetEnvelope _envelope(String suffix) => OcptChangesetEnvelope(
  changesetId: 'changeset-$suffix',
  originDeviceId: 'device-$suffix',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList('payload-$suffix'.codeUnits),
);

/// Run the tests of [OcptFolderRemoteStorage].
void main() {
  late Directory tempDir;
  late OcptFolderRemoteStorage storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_folder_remote_storage_test_');
    storage = OcptFolderRemoteStorage(tempDir);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('append/readSince', () {
    test('a round trip returns the same envelope', () async {
      final envelope = _envelope('a');

      final sequence = (await storage.append(envelope)).value!;
      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!;

      expect(stored, [OcptStoredChangeset(sequenceNumber: sequence, envelope: envelope)]);
    });

    test('two separate appends both become visible in sequence order', () async {
      final first = (await storage.append(_envelope('a'))).value!;
      final second = (await storage.append(_envelope('b'))).value!;

      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!;

      expect(stored.map((entry) => entry.sequenceNumber), [first, second]);
      expect(stored.map((entry) => entry.envelope.changesetId), ['changeset-a', 'changeset-b']);
    });

    test('sequence numbers are strictly monotonic', () async {
      final sequences = [
        (await storage.append(_envelope('a'))).value!,
        (await storage.append(_envelope('b'))).value!,
        (await storage.append(_envelope('c'))).value!,
      ];

      for (var i = 1; i < sequences.length; i++) {
        expect(sequences[i] > sequences[i - 1], isTrue);
      }
    });

    test('a cursor at the end of the log returns nothing new', () async {
      final second = (await storage.append(_envelope('a'))).value!;
      await storage.append(_envelope('b'));

      final stored = (await storage.readSince((await storage.append(_envelope('c'))).value!))
          .value!;

      expect(stored, isEmpty);
      // Reading from an earlier cursor still sees everything appended after it, including
      // [second]'s own follow-up.
      expect(((await storage.readSince(second)).value!).length, 2);
    });

    test('readSince past the very end of an empty log returns nothing', () async {
      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!;

      expect(stored, isEmpty);
    });
  });

  group('uploadSnapshot/fetchLatestSnapshot', () {
    test('a round trip returns the same descriptor and bytes', () async {
      const descriptor = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-a',
        sequenceUpTo: OcptSequenceNumber(3),
        byteLength: 4,
        contentDigest: 'digest-a',
      );
      final bytes = Uint8List.fromList([1, 2, 3, 4]);

      await storage.uploadSnapshot(descriptor, bytes);
      final fetched = (await storage.fetchLatestSnapshot()).value;

      expect(fetched, isNotNull);
      expect(fetched!.$1, descriptor);
      expect(fetched.$2, bytes);
    });

    test('fetching with nothing uploaded yet returns null', () async {
      expect((await storage.fetchLatestSnapshot()).value, isNull);
    });

    test('a later upload becomes the one fetched', () async {
      const first = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-a',
        sequenceUpTo: OcptSequenceNumber(1),
        byteLength: 1,
        contentDigest: 'digest-a',
      );
      const second = OcptSnapshotDescriptor(
        snapshotId: 'snapshot-b',
        sequenceUpTo: OcptSequenceNumber(2),
        byteLength: 1,
        contentDigest: 'digest-b',
      );

      await storage.uploadSnapshot(first, Uint8List.fromList([1]));
      await storage.uploadSnapshot(second, Uint8List.fromList([2]));

      final fetched = (await storage.fetchLatestSnapshot()).value;

      expect(fetched!.$1, second);
      expect(fetched.$2, Uint8List.fromList([2]));
    });
  });

  group('a directory that cannot be used', () {
    test('answers unreachable, carrying the failure', () async {
      final blocker = File('${tempDir.path}/blocker')..writeAsStringSync('x');
      final unusable = OcptFolderRemoteStorage(Directory('${blocker.path}/log'));

      final result = await unusable.append(_envelope('a'));

      expect(result.status, OcptRemoteStorageStatus.unreachable);
      expect(result.extraInfo, isA<OcptSyncTransportFailure>());
    });
  });

  group('the history', () {
    test('a replaced changeset stays at its place, with its date', () async {
      final sequence = (await storage.append(_envelope('a'))).value!;
      final blanked = OcptChangesetEnvelope(
        changesetId: 'changeset-a',
        originDeviceId: 'device-a',
        lamport: 1,
        createdAt: DateTime.utc(2027),
        payload: Uint8List.fromList('blank'.codeUnits),
      );

      final replaced = await storage.replaceChangeset(
        OcptStoredChangeset(sequenceNumber: sequence, envelope: blanked),
        replacedDigest: OcptChangesetReplacement.digestOf(_envelope('a')),
      );

      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!.single;
      expect(replaced.status, OcptRemoteStorageStatus.ok);
      expect(stored.sequenceNumber, sequence);
      expect(stored.envelope.payload, 'blank'.codeUnits);
      expect(stored.envelope.createdAt, DateTime.utc(2026));
    });

    test('a replacement made from a content no longer held writes nothing', () async {
      final sequence = (await storage.append(_envelope('a'))).value!;
      Future<OcptRemoteStorageStatus> replace(String content) async =>
          (await storage.replaceChangeset(
            OcptStoredChangeset(
              sequenceNumber: sequence,
              envelope: OcptChangesetEnvelope(
                changesetId: _envelope('a').changesetId,
                originDeviceId: _envelope('a').originDeviceId,
                lamport: 1,
                createdAt: DateTime.utc(2026),
                payload: Uint8List.fromList(content.codeUnits),
              ),
            ),
            replacedDigest: OcptChangesetReplacement.digestOf(_envelope('a')),
          )).status;

      expect(await replace('first'), OcptRemoteStorageStatus.ok);
      expect(await replace('second'), OcptRemoteStorageStatus.outdated);
      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!.single;
      expect(stored.envelope.payload, 'first'.codeUnits);
    });

    test('another changeset, or none, at that place is refused', () async {
      final sequence = (await storage.append(_envelope('a'))).value!;

      final other = await storage.replaceChangeset(
        OcptStoredChangeset(sequenceNumber: sequence, envelope: _envelope('b')),
        replacedDigest: OcptChangesetReplacement.digestOf(_envelope('a')),
      );
      final none = await storage.replaceChangeset(
        OcptStoredChangeset(sequenceNumber: sequence.next(), envelope: _envelope('a')),
        replacedDigest: OcptChangesetReplacement.digestOf(_envelope('a')),
      );

      expect((other.extraInfo! as OcptSyncError).code, OcptSyncErrorCode.changesetMismatch);
      expect((none.extraInfo! as OcptSyncError).code, OcptSyncErrorCode.unknownChangeset);
      final stored = (await storage.readSince(OcptSequenceNumber.zero)).value!.single;
      expect(stored.envelope, _envelope('a'));
    });

    test('the mark is kept, replaced and forgotten', () async {
      expect((await storage.readHistoryMark()).value, isNull);

      await storage.writeHistoryMark('first');
      await storage.writeHistoryMark('second');
      expect((await storage.readHistoryMark()).value, 'second');

      await storage.writeHistoryMark(null);
      final read = await storage.readHistoryMark();
      expect(read.status, OcptRemoteStorageStatus.ok);
      expect(read.value, isNull);
    });

    test('only the last copy is kept', () async {
      for (final id in ['first', 'second']) {
        await storage.uploadSnapshot(
          OcptSnapshotDescriptor(
            snapshotId: id,
            sequenceUpTo: OcptSequenceNumber.zero,
            byteLength: 1,
            contentDigest: id,
          ),
          Uint8List.fromList([1]),
        );
      }

      final names = Directory('${tempDir.path}/snapshots')
          .listSync()
          .map((entry) => entry.uri.pathSegments.last)
          .toSet();

      expect(names, {'second.json', 'second.bin', 'LATEST'});
    });
  });

  group('sendPresence/presenceStream', () {
    test('presenceStream emits nothing — a plain directory has no peer to reach', () async {
      final frames = <String>[];
      final subscription = storage.presenceStream.listen(frames.add);

      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(frames, isEmpty);
    });

    test('sendPresence is a harmless no-op', () {
      expect(() => storage.sendPresence('a presence payload'), returnsNormally);
    });
  });
}
