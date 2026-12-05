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

/// Get a new id for a revision a replica seals from its own edits: unique, and nothing else.
String ocptSealedRevisionId() => const Uuid().v4();

/// Get the id of the conflict raised by the hunk number [hunkIndex] of the step that merged the
/// revision [leafId] into the revisions [mergedIds]: a conflict two replicas detect is a single
/// row, whatever order they received the revisions in.
String ocptHunkConflictId({
  required Iterable<String> mergedIds,
  required String leafId,
  required int hunkIndex,
}) => const Uuid().v5(
  _ocptRevisionIdNamespace,
  'hunk/${(mergedIds.toList()..sort()).join(',')}/$leafId/$hunkIndex',
);

/// Get the id of the conflict raised when the whole text of one side of the step that merged the
/// revision [leafId] into the revisions [mergedIds] had to be set aside, for want of a common
/// ancestor.
String ocptFullTextConflictId({required Iterable<String> mergedIds, required String leafId}) =>
    const Uuid().v5(
      _ocptRevisionIdNamespace,
      'text/${(mergedIds.toList()..sort()).join(',')}/$leafId',
    );

/// Get the id of the step that merged the revision [leafId] into the revisions [mergedIds]: what
/// the conflicts that step raised have in common, and what a later step over other revisions does
/// not.
String ocptMergeStepId({required Iterable<String> mergedIds, required String leafId}) =>
    const Uuid().v5(
      _ocptRevisionIdNamespace,
      'step/${(mergedIds.toList()..sort()).join(',')}/$leafId',
    );
