// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

/// The bytes of a blob distinguishable from any other by [text].
Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// The id of the blob [bytes].
String _idOf(Uint8List bytes) => sha256.convert(bytes).toString();

/// Run the blob calls against every transport: the folder, a relay served in-process, and the
/// answers of an older relay.
void main() {
  group('OcptFolderRemoteStorage blobs', () {
    late Directory directory;
    late OcptFolderRemoteStorage storage;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('ocpt_folder_blobs_test_');
      storage = OcptFolderRemoteStorage(directory);
    });

    tearDown(() => directory.delete(recursive: true));

    _sharedBlobScenarios(() => storage);

    test('refuses bytes that do not hash to the id they come under, and a malformed id', () async {
      final bytes = _bytes('photo');

      final wrongId = await storage.putBlob(_idOf(_bytes('other')), bytes);
      final badId = await storage.putBlob('../escape', bytes);
      final readBad = await storage.getBlob('../escape');

      final deleteBad = await storage.deleteBlob('../escape');

      expect(deleteBad.status, OcptBlobStatus.rejected);
      expect(wrongId.status, OcptBlobStatus.rejected);
      expect(badId.status, OcptBlobStatus.rejected);
      expect(readBad.status, OcptBlobStatus.unknownBlob);
      expect((await storage.listBlobs()).value, isEmpty);
    });

    test('keeps no half-written file under the id of a blob', () async {
      final bytes = _bytes('photo');
      await storage.putBlob(_idOf(bytes), bytes);

      final names = Directory('${directory.path}/blobs').listSync().map((e) => e.path).toList();

      expect(names, ['${directory.path}/blobs/${_idOf(bytes)}']);
    });
  });

  group('OcptRelayRemoteStorage blobs against a relay', () {
    late OcptRelayStore store;
    late HttpServer server;
    late OcptRelayRemoteStorage storage;
    late HttpOverrides? previousOverrides;

    setUp(() async {
      // `flutter test` installs a global HttpOverrides that fails every real request.
      previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      store = OcptRelayStore(':memory:', maxBlobBytes: 16, blobQuotaBytes: 40);
      server = await shelf_io.serve(
        OcptRelayServer(store: store, enrolmentSecret: 'secret').handler,
        'localhost',
        0,
      );
      storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('http://localhost:${server.port}'),
        projectId: 'project-1',
        token: 'token-1',
        enrolmentSecret: 'secret',
      );
      // The project exists once something was appended to it.
      await storage.append(
        OcptChangesetEnvelope(
          changesetId: 'c1',
          originDeviceId: 'd1',
          lamport: 1,
          createdAt: DateTime.utc(2026),
          payload: _bytes('x'),
        ),
      );
    });

    tearDown(() async {
      storage.dispose();
      await server.close(force: true);
      store.close();
      HttpOverrides.global = previousOverrides;
    });

    _sharedBlobScenarios(() => storage);

    test('answers payloadTooLarge over the relay cap for one blob', () async {
      final bytes = _bytes('a blob longer than sixteen bytes');

      final put = await storage.putBlob(_idOf(bytes), bytes);

      expect(put.status, OcptBlobStatus.payloadTooLarge);
    });

    test('answers payloadTooLarge for a body far over the cap, cut before it is read', () async {
      final bytes = Uint8List(8 * 1024 * 1024);

      final put = await storage.putBlob(_idOf(bytes), bytes);

      expect(put.status, OcptBlobStatus.payloadTooLarge);
    });

    test('answers quotaExceeded once the project holds as much as the quota allows', () async {
      for (final text in ['aaaaaaaaaaaaaaa', 'bbbbbbbbbbbbbbb']) {
        final bytes = _bytes(text);
        expect((await storage.putBlob(_idOf(bytes), bytes)).status, OcptBlobStatus.ok);
      }
      final bytes = _bytes('ccccccccccccccc');

      final put = await storage.putBlob(_idOf(bytes), bytes);

      expect(put.status, OcptBlobStatus.quotaExceeded);
    });

    test('answers rejected, not unsupported, for a project the relay never heard of', () async {
      final stranger = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('http://localhost:${server.port}'),
        projectId: 'unknown-project',
        token: 'token-1',
      );
      addTearDown(stranger.dispose);

      final has = await stranger.hasBlob(_idOf(_bytes('x')));
      final list = await stranger.listBlobs();

      final delete = await stranger.deleteBlob(_idOf(_bytes('x')));

      expect(has.status, OcptBlobStatus.rejected);
      expect(list.status, OcptBlobStatus.rejected);
      expect(delete.status, OcptBlobStatus.rejected);
    });
  });

  group('OcptRelayRemoteStorage blobs against an older relay', () {
    late OcptRelayRemoteStorage storage;

    setUp(() {
      // An older relay's router has no blob route: a bare 404, with no body of ours.
      storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        projectId: 'project-1',
        token: 'token-1',
        httpClient: MockClient((request) async => http.Response('Route not found', 404)),
      );
    });

    test('every blob call is unsupported', () async {
      final bytes = _bytes('photo');

      expect((await storage.putBlob(_idOf(bytes), bytes)).status, OcptBlobStatus.unsupported);
      expect((await storage.getBlob(_idOf(bytes))).status, OcptBlobStatus.unsupported);
      expect((await storage.hasBlob(_idOf(bytes))).status, OcptBlobStatus.unsupported);
      expect((await storage.listBlobs()).status, OcptBlobStatus.unsupported);
      expect((await storage.deleteBlob(_idOf(bytes))).status, OcptBlobStatus.unsupported);
    });

    test(
      'a relay that carries blobs but cannot delete them is unsupported for that only',
      () async {
        final older = OcptRelayRemoteStorage(
          logger: const SilentLogger(),
          relayBaseUri: Uri.parse('https://relay.example.org/'),
          projectId: 'project-1',
          token: 'token-1',
          httpClient: MockClient(
            (request) async => request.method == 'DELETE'
                ? http.Response('Route not found', 404)
                : http.Response('', 204),
          ),
        );
        addTearDown(older.dispose);
        final bytes = _bytes('photo');

        expect((await older.deleteBlob(_idOf(bytes))).status, OcptBlobStatus.unsupported);
        expect((await older.putBlob(_idOf(bytes), bytes)).status, OcptBlobStatus.ok);
      },
    );
  });

  group('OcptRelayRemoteStorage blobs, unreachable', () {
    test('a transport that throws answers unreachable', () async {
      final storage = OcptRelayRemoteStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.parse('https://relay.example.org/'),
        projectId: 'project-1',
        token: 'token-1',
        httpClient: MockClient((request) async => throw const SocketException('down')),
      );

      expect((await storage.getBlob(_idOf(_bytes('x')))).status, OcptBlobStatus.unreachable);
      expect((await storage.listBlobs()).status, OcptBlobStatus.unreachable);
      expect((await storage.deleteBlob(_idOf(_bytes('x')))).status, OcptBlobStatus.unreachable);
    });
  });
}

/// Register the scenarios every transport answers the same way.
void _sharedBlobScenarios(OcptRemoteStorage Function() storage) {
  test('a blob put comes back, is listed and is held', () async {
    final bytes = _bytes('photo');
    final id = _idOf(bytes);

    final put = await storage().putBlob(id, bytes);
    final got = await storage().getBlob(id);
    final has = await storage().hasBlob(id);
    final list = await storage().listBlobs();

    expect(put.status, OcptBlobStatus.ok);
    expect(got.status, OcptBlobStatus.ok);
    expect(got.value, bytes);
    expect(has.status, OcptBlobStatus.ok);
    expect(list.value, [id]);
  });

  test('putting the same blob twice is fine', () async {
    final bytes = _bytes('photo');

    expect((await storage().putBlob(_idOf(bytes), bytes)).status, OcptBlobStatus.ok);
    expect((await storage().putBlob(_idOf(bytes), bytes)).status, OcptBlobStatus.ok);
    expect((await storage().listBlobs()).value, hasLength(1));
  });

  test('a deleted blob is gone, and may be put back', () async {
    final bytes = _bytes('photo');
    final id = _idOf(bytes);
    await storage().putBlob(id, bytes);

    final deleted = await storage().deleteBlob(id);

    expect(deleted.status, OcptBlobStatus.ok);
    expect((await storage().hasBlob(id)).status, OcptBlobStatus.unknownBlob);
    expect((await storage().listBlobs()).value, isEmpty);
    expect((await storage().putBlob(id, bytes)).status, OcptBlobStatus.ok);
    expect((await storage().getBlob(id)).value, bytes);
  });

  test('deleting a blob the transport does not hold is fine', () async {
    final deleted = await storage().deleteBlob(_idOf(_bytes('never sent')));

    expect(deleted.status, OcptBlobStatus.ok);
  });

  test('a blob the transport does not hold is unknown', () async {
    final id = _idOf(_bytes('never sent'));

    final got = await storage().getBlob(id);
    final has = await storage().hasBlob(id);

    expect(got.status, OcptBlobStatus.unknownBlob);
    expect(got.value, isNull);
    expect(has.status, OcptBlobStatus.unknownBlob);
    expect((await storage().listBlobs()).value, isEmpty);
  });
}
