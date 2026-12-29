// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// A document the user picked, read and ready to be copied into the project as it is.
class OcptOwnedDocument extends Equatable {
  /// The bytes of the file.
  final Uint8List bytes;

  /// The SHA-256 of [bytes], as lowercase hex.
  final String contentDigest;

  /// The lowercase extension of the file, without its dot.
  final String extension;

  /// The name the user knows the file by.
  final String originalName;

  /// Get the size of the file in bytes.
  int get byteLength => bytes.length;

  /// Class constructor
  const OcptOwnedDocument({
    required this.bytes,
    required this.contentDigest,
    required this.extension,
    required this.originalName,
  });

  /// Get a string representation of the object, which names neither the file nor its bytes.
  @override
  String toString() => "OcptOwnedDocument(contentDigest: $contentDigest)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [contentDigest, extension, originalName];
}
