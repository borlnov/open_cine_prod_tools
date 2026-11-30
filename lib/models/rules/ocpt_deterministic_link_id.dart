// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:uuid/uuid.dart';

/// The fixed namespace [ocptDeterministicLinkId] mints its ids from, through UUID v5.
///
/// **Never changes.** A v5 UUID is `hash(namespace, name)`: two replicas mint the same id for the
/// same pair only as long as they share the same namespace, so this constant is fixed forever the
/// moment the build that reads it first ships. The value itself carries no meaning; it was minted
/// once as an ordinary random UUID v4 and frozen here.
const _ocptLinkIdNamespace = '0b7c1d52-6e93-4c2f-8a15-d4f09e6a3b78';

/// Get the id the row of [tableName] that links [parentIds] must get when a service creates it.
///
/// A link row (a scene's set, a role's element, a slot's cast line, a scene's breakdown sheet...) is
/// one row per pair (or one per parent): the services already look the pair up before creating it,
/// but two replicas that create it apart cannot see each other, and a random id would leave two
/// rows for one fact once they sync. Deterministic in the table and the ids, in this order: the
/// two creations are the same row, and the per-column merge settles what they wrote.
String ocptDeterministicLinkId({required String tableName, required List<String> parentIds}) =>
    const Uuid().v5(_ocptLinkIdNamespace, '$tableName/${parentIds.join('/')}');
