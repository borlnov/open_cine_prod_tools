// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

/// The namespace of every identifier derived from a screenplay's revisions.
const _ocptRevisionIdNamespace = '9b1f6c3e-2d84-4a07-8e5b-c3a7d0f16e92';

/// Get the SHA-256 digest of [text], as a lower-case hexadecimal string: what a revision records of
/// the text it stands for, so a reconstruction can be checked.
String ocptTextDigest(String text) => sha256.convert(utf8.encode(text)).toString();

/// Get the id of the root revision of the screenplay [screenplayId] for the text whose digest is
/// [textDigest]: two replicas holding the same text derive the same root.
String ocptRootRevisionId({required String screenplayId, required String textDigest}) =>
    const Uuid().v5(_ocptRevisionIdNamespace, 'root/$screenplayId/$textDigest');

/// Get the id of the revision merging [firstId] and [secondId], whichever order they are given in:
/// the two replicas that merge the same two revisions write the same row.
String ocptMergeRevisionId(String firstId, String secondId) {
  final sorted = [firstId, secondId]..sort();

  return const Uuid().v5(_ocptRevisionIdNamespace, 'merge/${sorted[0]}/${sorted[1]}');
}

/// Get the id of the conflict raised by the hunk number [hunkIndex] of the merge [revisionId]: a
/// conflict both replicas detect is a single row.
String ocptHunkConflictId({required String revisionId, required int hunkIndex}) =>
    const Uuid().v5(_ocptRevisionIdNamespace, 'hunk/$revisionId/$hunkIndex');

/// Get the id of the conflict raised when the whole text of one side of the merge [revisionId] had
/// to be set aside, for want of a common ancestor.
String ocptFullTextConflictId({required String revisionId}) =>
    const Uuid().v5(_ocptRevisionIdNamespace, 'text/$revisionId');
