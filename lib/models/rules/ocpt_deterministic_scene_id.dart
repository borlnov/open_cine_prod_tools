// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

/// The fixed namespace [ocptDeterministicSceneId] mints its ids from, through UUID v5.
///
/// **Never changes.** A v5 UUID is `hash(namespace, name)`: two replicas mint the same id for the
/// same input only as long as they share the same namespace, so this constant is fixed forever the
/// moment the build that reads it first ships. The value itself carries no meaning; it was minted
/// once as an ordinary random UUID v4 and frozen here.
const _ocptSceneIdNamespace = '5d2e8a7c-3f41-4b6a-9c0e-71a4f3b82d16';

/// Get the id a scene heading gets when a save creates it: the heading at [headingIndex] of the
/// text [fountainText] of the screenplay [screenplayId].
///
/// Deterministic in the three: two replicas that save the same text of the same screenplay mint
/// the same scene, instead of two rows for one scene that every table naming a scene by id would
/// then have to choose between. The text enters through its SHA-256 digest, so the name stays short
/// whatever the screenplay's length.
String ocptDeterministicSceneId({
  required String screenplayId,
  required String fountainText,
  required int headingIndex,
}) {
  final digest = sha256.convert(utf8.encode(fountainText));

  return const Uuid().v5(_ocptSceneIdNamespace, '$screenplayId/$digest/$headingIndex');
}
