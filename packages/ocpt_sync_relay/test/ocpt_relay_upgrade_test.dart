// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

/// Get the changeset [changesetId].
OcptChangesetEnvelope _envelope(String changesetId) => OcptChangesetEnvelope(
  changesetId: changesetId,
  originDeviceId: 'device-1',
  lamport: 1,
  createdAt: DateTime.utc(2026),
  payload: Uint8List.fromList([1, 2, 3]),
);

/// Get [json] as the bytes the store keeps it as.
Uint8List _stored(Map<String, dynamic> json) => Uint8List.fromList(utf8.encode(jsonEncode(json)));

/// Run the tests of what [OcptRelayStore] does with the database of an older relay.
void main() {
  late Directory directory;
  late String path;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('ocpt_relay_upgrade_');
    path = '${directory.path}/relay.sqlite';
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// Run [write] on the database.
  T onDatabase<T>(T Function(Database database) write) {
    final database = sqlite3.open(path);
    final result = write(database);
    database.dispose();

    return result;
  }

  /// Write a database as a relay without history marks left it: of each project, a snapshot
  /// reaching a position and the changesets held at some sequence numbers.
  void writeOlderDatabase(Map<String, (int, List<int>)> projects) {
    OcptRelayStore(path).close();
    onDatabase((database) {
      database.execute('DROP TABLE history_marks');
      for (final MapEntry(key: project, value: (upTo, sequences)) in projects.entries) {
        for (final sequence in sequences) {
          database.execute('INSERT INTO changesets VALUES (?, ?, ?, ?)', [
            project,
            sequence,
            _stored(_envelope('$project-$sequence').toJson()),
            '$project-$sequence',
          ]);
        }
        final descriptor = OcptSnapshotDescriptor(
          snapshotId: 'snapshot-$project',
          sequenceUpTo: OcptSequenceNumber(upTo),
          byteLength: 0,
          contentDigest: '',
        );
        database.execute('INSERT INTO snapshots VALUES (?, ?, ?, ?, 1)', [
          project,
          descriptor.snapshotId,
          _stored(descriptor.toJson()),
          Uint8List(0),
        ]);
      }
    });
  }

  /// Get the sequence numbers and ids of what [store] holds of [project] after [cursor].
  List<(int, String)> log(OcptRelayStore store, String project, [int cursor = 0]) => [
    for (final entry in store.readSince(project, OcptSequenceNumber(cursor)))
      (entry.sequenceNumber.value, entry.envelope.changesetId),
  ];

  test('changes left behind the snapshot by the old numbering are numbered above it', () {
    // The old relay emptied the first log at 7 and counted from 1 again. In the second one, one
    // change was left behind the snapshot and another is already above it.
    writeOlderDatabase({
      'a': (7, [1, 2, 3]),
      'b': (5, [2, 9]),
    });

    final store = OcptRelayStore(path);

    // A device whose cursor is at 7, or a joiner starting at the snapshot, reads them in order.
    expect(log(store, 'a', 7), [(8, 'a-1'), (9, 'a-2'), (10, 'a-3')]);
    expect(log(store, 'a'), log(store, 'a', 7));
    expect(log(store, 'b'), [(9, 'b-9'), (10, 'b-2')]);
    expect(store.append('a', _envelope('next')), const OcptSequenceNumber(11));
    store.close();
  });

  test('it is done once: a later start moves nothing', () {
    writeOlderDatabase({
      'a': (7, [1]),
    });
    final first = OcptRelayStore(path);
    // A snapshot reaching further than the whole log, as any upload from now on may.
    first.uploadSnapshot(
      'a',
      const OcptSnapshotDescriptor(
        snapshotId: 'later',
        sequenceUpTo: OcptSequenceNumber(20),
        byteLength: 0,
        contentDigest: '',
      ),
      Uint8List(0),
    );
    final held = log(first, 'a');
    first.close();

    final second = OcptRelayStore(path);

    expect(log(second, 'a'), held);
    second.close();
  });

  test('a start cut in the middle leaves the older database whole', () {
    writeOlderDatabase({
      'a': (7, [1, 2]),
    });
    onDatabase((database) {
      database
        ..execute("INSERT INTO snapshots VALUES ('a', 'superseded', x'7b7d', x'', 0)")
        ..execute(
          'CREATE TRIGGER cut BEFORE UPDATE ON changesets WHEN old.sequence = 2 '
          "BEGIN SELECT RAISE(ABORT, 'cut'); END",
        );
    });

    expect(() => OcptRelayStore(path), throwsA(isA<SqliteException>()));

    onDatabase((database) {
      List<Object?> column(String query) => [
        for (final row in database.select(query)) row.values.first,
      ];
      expect(column('SELECT sequence FROM changesets ORDER BY sequence'), [1, 2]);
      expect(column('SELECT snapshotId FROM snapshots ORDER BY rowid'), [
        'snapshot-a',
        'superseded',
      ]);
      expect(column("SELECT name FROM sqlite_master WHERE name = 'history_marks'"), isEmpty);
      database.execute('DROP TRIGGER cut');
    });
    final store = OcptRelayStore(path);
    expect(log(store, 'a'), [(8, 'a-1'), (9, 'a-2')]);
    store.close();
  });

  test('a changeset stored without its id is replaced by it only, and then known', () {
    onDatabase((database) {
      database
        ..execute(
          'CREATE TABLE changesets (projectId TEXT NOT NULL, sequence INTEGER NOT NULL, '
          'payload BLOB NOT NULL, PRIMARY KEY (projectId, sequence))',
        )
        ..execute('INSERT INTO changesets VALUES (?, ?, ?)', [
          'a',
          1,
          _stored(_envelope('old').toJson()),
        ]);
    });
    final store = OcptRelayStore(path);
    Object? heldId() => onDatabase(
      (database) => database.select('SELECT changesetId FROM changesets').single.values.single,
    );
    expect(heldId(), isNull);
    OcptRelayChangesetReplaceOutcome replace(String id) => store.replaceChangeset(
      'a',
      const OcptSequenceNumber(1),
      _envelope(id),
      replacedDigest: OcptChangesetReplacement.digestOf(_envelope(id)),
    );

    expect(replace('other'), OcptRelayChangesetReplaceOutcome.identityMismatch);
    expect(heldId(), isNull);
    expect(replace('old'), OcptRelayChangesetReplaceOutcome.replaced);

    expect(heldId(), 'old');
    expect(store.append('a', _envelope('old')), const OcptSequenceNumber(1));
    expect(log(store, 'a'), [(1, 'old')]);
    store.close();
  });

  test('a change the former push cursor had passed is sent by the next reconciliation', () async {
    // The upstream holds what was pushed at 12, and never got what sits at 11.
    final upstreamStore = OcptRelayStore(':memory:');
    final server = await shelf_io.serve(
      OcptRelayServer(store: upstreamStore, enrolmentSecret: 'secret').handler,
      'localhost',
      0,
    );
    final upstream = OcptRelayUpstreamClient(
      baseUri: Uri.parse('http://localhost:${server.port}'),
      token: 'token-1',
    );
    addTearDown(() async {
      upstream.close();
      await server.close(force: true);
      upstreamStore.close();
    });
    await upstream.appendChangeset('a', _envelope('a-12'), enrolmentSecret: 'secret');
    writeOlderDatabase({});
    onDatabase((database) {
      for (final sequence in [11, 12]) {
        database.execute('INSERT INTO changesets VALUES (?, ?, ?, ?)', [
          'a',
          sequence,
          _stored(_envelope('a-$sequence').toJson()),
          'a-$sequence',
        ]);
      }
      database.execute('INSERT INTO reconcile_cursors VALUES (?, ?, 12, 1)', [
        upstream.baseUri.toString(),
        'a',
      ]);
    });
    final store = OcptRelayStore(path);
    final reconciler = OcptRelayReconciler(store: store, upstream: upstream);

    final first = await reconciler.reconcileProject(projectId: 'a');

    expect({for (final entry in log(upstreamStore, 'a')) entry.$2}, {'a-11', 'a-12'});
    expect(first.pulled, 0);
    final second = await reconciler.reconcileProject(projectId: 'a');
    expect((second.pushed, second.pulled), (0, 0));
    final cursors = store.reconcileCursors(upstream: upstream.baseUri.toString(), projectId: 'a');
    store.close();
    final restarted = OcptRelayStore(path);
    expect(
      restarted.reconcileCursors(upstream: upstream.baseUri.toString(), projectId: 'a'),
      cursors,
    );
    restarted.close();
  });
}
