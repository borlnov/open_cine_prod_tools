// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The identity of a content-addressed blob: the lowercase hexadecimal SHA-256 digest of its
/// bytes, 64 characters long.
///
/// A relay stores a blob under this id for a project and refuses an upload whose bytes do not hash
/// to the id they are sent under, so the id is both the key and the integrity check — and two
/// uploads of the same bytes are, by construction, the same blob. This class only states the shape
/// of an id and validates it; it computes no digest, which keeps this package free of any hashing
/// dependency (the app and the relay each hash with their own).
abstract final class OcptBlobId {
  /// The number of characters of an id: a SHA-256 digest is 32 bytes, written as 64 hex digits.
  static const length = 64;

  /// The shape of an id: exactly [length] lowercase hexadecimal digits.
  static final RegExp _pattern = RegExp(r'^[0-9a-f]{64}$');

  /// Tell whether [value] is a well-formed blob id: [length] lowercase hexadecimal digits, with
  /// nothing before or after.
  static bool isValid(String value) => _pattern.hasMatch(value);

  /// Throw [FormatException] naming [value] when it is not a well-formed blob id, and return it
  /// untouched otherwise, so a caller can validate and use an id in one expression.
  static String require(String value) {
    if (!isValid(value)) {
      throw FormatException('not a blob id (expected $length lowercase hex digits)', value);
    }

    return value;
  }
}
