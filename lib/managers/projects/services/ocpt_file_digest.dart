// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Above how many bytes a file is hashed in an isolate of its own, so that the interface does not
/// stop while it is.
const ocptDigestInIsolateThreshold = 256 * 1024;

/// Get the SHA-256 of [bytes] in lowercase hex, hashed away from the caller's isolate when they are
/// more than [ocptDigestInIsolateThreshold].
Future<String> ocptFileDigestOf(Uint8List bytes) async =>
    bytes.length > ocptDigestInIsolateThreshold
    ? Isolate.run(() => _digestOf(bytes))
    : _digestOf(bytes);

/// Get the SHA-256 of [bytes] in lowercase hex.
String _digestOf(Uint8List bytes) => sha256.convert(bytes).toString();
