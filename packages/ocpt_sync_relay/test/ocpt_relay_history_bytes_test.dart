// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

/// What must not stay on disk. Its twelve bytes make its base 64 repeat too, so that a piece of it
/// is found wherever a page boundary cuts the rest.
const _marker = 'ERASE-ME-NOW';

/// The marker repeated over several database pages.
final _content = Uint8List.fromList(utf8.encode(_marker * 2000));

/// Get the changeset [changesetId] carrying [payload].
OcptChangesetEnvelope _envelope(String changesetId, Uint8List payload) => OcptChangesetEnvelope(
  changesetId: changesetId,
  originDeviceId: 'device-1',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: payload,
);

/// Upload [bytes] as the snapshot [snapshotId] of the project.
void _upload(OcptRelayStore store, String snapshotId, Uint8List bytes) => store.uploadSnapshot(
  'project-1',
  OcptSnapshotDescriptor(
    snapshotId: snapshotId,
    sequenceUpTo: OcptSequenceNumber.zero,
    byteLength: bytes.length,
    contentDigest: sha256.convert(bytes).toString(),
  ),
  bytes,
);

/// Run the tests of what [OcptRelayStore] leaves on disk of what it supersedes.
void main() {
  late Directory directory;
  late String path;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('ocpt_relay_bytes_');
    path = '${directory.path}/relay.sqlite';
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// Tell whether a file of the database holds [text].
  bool onDisk(String text) => directory.listSync().whereType<File>().any(
    (file) => latin1.decode(file.readAsBytesSync()).contains(text),
  );

  final asStored = base64Encode(utf8.encode(_marker));

  /// Fill the log so that what is replaced sits among other changesets, then replace and
  /// supersede, checking the disk while the store is still open and once it is closed.
  void supersede() {
    final store = OcptRelayStore(path);
    final plain = Uint8List.fromList(List.filled(900, 7));
    for (var i = 1; i <= 40; i++) {
      store.append('project-1', _envelope('changeset-$i', i == 20 ? _content : plain));
    }
    _upload(store, 'snapshot-1', _content);
    expect(onDisk(_marker), isTrue);
    expect(onDisk(asStored), isTrue);

    store.replaceChangeset(
      'project-1',
      const OcptSequenceNumber(20),
      _envelope('changeset-20', plain),
      replacedDigest: OcptChangesetReplacement.digestOf(_envelope('changeset-20', _content)),
    );
    expect(onDisk(asStored), isFalse);

    _upload(store, 'snapshot-2', plain);
    expect(onDisk(_marker), isFalse);

    store.close();
    expect(onDisk(asStored), isFalse);
    expect(onDisk(_marker), isFalse);
  }

  test('what is replaced or superseded leaves the database at once', supersede);

  test('it leaves the write-ahead log at once too', () {
    sqlite3.open(path)
      ..execute('PRAGMA journal_mode = WAL')
      ..dispose();

    supersede();
  });

  /// Replace a changeset while another connection is reading the database, whose write-ahead log
  /// then cannot be emptied, and get that connection, done reading.
  (OcptRelayStore, Database) replaceUnderAReader() {
    sqlite3.open(path)
      ..execute('PRAGMA journal_mode = WAL')
      ..dispose();
    final store = OcptRelayStore(path)..append('project-1', _envelope('changeset-1', _content));
    final reader = sqlite3.open(path)
      ..execute('BEGIN')
      ..select('SELECT COUNT(*) FROM changesets');

    store.replaceChangeset(
      'project-1',
      const OcptSequenceNumber(1),
      _envelope('changeset-1', Uint8List(0)),
      replacedDigest: OcptChangesetReplacement.digestOf(_envelope('changeset-1', _content)),
    );

    expect(onDisk(asStored), isTrue);
    reader.execute('COMMIT');

    return (store, reader);
  }

  test('a write-ahead log a reader held is emptied by the next write', () {
    final (store, reader) = replaceUnderAReader();

    store.saveHistoryMark('project-1', 'mark');

    expect(onDisk(asStored), isFalse);
    reader.dispose();
    store.close();
  });

  test('a write-ahead log a reader held is emptied at the next start', () {
    final (store, reader) = replaceUnderAReader();
    // The reader stays open, so that closing the store does not empty the log by itself.
    store.close();
    expect(onDisk(asStored), isTrue);

    final next = OcptRelayStore(path);

    expect(onDisk(asStored), isFalse);
    next.close();
    reader.dispose();
  });

  /// Write the snapshots [held] into a new database as an older relay did, where the number of a
  /// snapshot may be anything, the one flagged being what it served.
  void writeOlderSnapshots(List<(String, int, Uint8List, bool)> held) {
    OcptRelayStore(path).close();
    final older = sqlite3.open(path);
    for (final (id, upTo, bytes, isLatest) in held) {
      final descriptor = OcptSnapshotDescriptor(
        snapshotId: id,
        sequenceUpTo: OcptSequenceNumber(upTo),
        byteLength: bytes.length,
        contentDigest: sha256.convert(bytes).toString(),
      );
      older.execute('INSERT INTO snapshots VALUES (?, ?, ?, ?, ?)', [
        'project-1',
        id,
        Uint8List.fromList(utf8.encode(jsonEncode(descriptor.toJson()))),
        bytes,
        if (isLatest) 1 else 0,
      ]);
    }
    older.dispose();
  }

  /// Open the database, and get the id of the snapshot it then serves.
  String servedAfterOpening() {
    final store = OcptRelayStore(path);
    final served = store.fetchLatestSnapshot('project-1')!.$1.snapshotId;
    store.close();

    return served;
  }

  test('opening the database of an older relay keeps the snapshot it served', () {
    writeOlderSnapshots([
      ('share-day', 3000, _content, false),
      ('served', 45, Uint8List.fromList(utf8.encode('kept')), true),
    ]);

    expect(servedAfterOpening(), 'served');
    expect(onDisk(_marker), isFalse);
  });

  test('with no snapshot flagged, the one stored last is kept', () {
    writeOlderSnapshots([
      ('first', 3000, _content, false),
      ('last', 45, Uint8List.fromList(utf8.encode('kept')), false),
    ]);

    expect(servedAfterOpening(), 'last');
    expect(onDisk(_marker), isFalse);
  });
}
