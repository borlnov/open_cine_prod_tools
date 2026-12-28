// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';

/// Read and write the large bodies of the relay's routes: a whole log, a full copy of a project.
/// Past [_isolateThreshold] bytes the work runs in an isolate, so that the interface is not held.
abstract final class OcptRelayCodecOps {
  /// The size from which a body is handled away from the calling isolate.
  static const _isolateThreshold = 256 * 1024;

  /// Read the changesets of [body], the answer of the changesets route.
  static Future<List<OcptStoredChangeset>> readLog(Uint8List body) =>
      body.length < _isolateThreshold ? Future.sync(() => _log(body)) : _logApart(body);

  /// Read the descriptor and the bytes of [body], the answer of the snapshot route.
  static Future<(OcptSnapshotDescriptor, Uint8List)> readSnapshot(Uint8List body) =>
      body.length < _isolateThreshold ? Future.sync(() => _snapshot(body)) : _snapshotApart(body);

  /// Write the body that uploads [bytes] under [descriptor], the JSON of its descriptor.
  static Future<Uint8List> writeSnapshot(Map<String, dynamic> descriptor, Uint8List bytes) =>
      bytes.length < _isolateThreshold
      ? Future.sync(() => _upload(descriptor, bytes))
      : _uploadApart(descriptor, bytes);

  /// Run [_log] in an isolate. Each of these is a method of its own, so that the closure sent
  /// there holds its arguments and nothing else.
  static Future<List<OcptStoredChangeset>> _logApart(Uint8List body) =>
      Isolate.run(() => _log(body));

  /// Run [_snapshot] in an isolate.
  static Future<(OcptSnapshotDescriptor, Uint8List)> _snapshotApart(Uint8List body) =>
      Isolate.run(() => _snapshot(body));

  /// Run [_upload] in an isolate.
  static Future<Uint8List> _uploadApart(Map<String, dynamic> descriptor, Uint8List bytes) =>
      Isolate.run(() => _upload(descriptor, bytes));

  /// Decode the changesets of [body].
  static List<OcptStoredChangeset> _log(Uint8List body) => [
    for (final entry in jsonDecode(utf8.decode(body)) as List<dynamic>)
      OcptStoredChangeset.fromJson(entry as Map<String, dynamic>),
  ];

  /// Decode the descriptor and the bytes of [body].
  static (OcptSnapshotDescriptor, Uint8List) _snapshot(Uint8List body) {
    final json = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;

    return (
      OcptSnapshotDescriptor.fromJson(json['descriptor'] as Map<String, dynamic>),
      base64Decode(json['bytes'] as String),
    );
  }

  /// Encode the upload of [bytes] under [descriptor].
  static Uint8List _upload(Map<String, dynamic> descriptor, Uint8List bytes) =>
      utf8.encode(jsonEncode({'descriptor': descriptor, 'bytes': base64Encode(bytes)}));
}
