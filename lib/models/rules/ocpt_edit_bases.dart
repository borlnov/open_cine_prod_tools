// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

/// The values a save started from, by `(SQL table name, row id)` then by Dart column name.
///
/// A person edits a value shown on screen: if the project holds another value than the one the edit
/// started from when the save runs, a write of another replica came in between, and the save
/// replaces it. `OcptRowStampService.writeAndStamp` compares and tells what it replaces.
typedef OcptEditBases = Map<(String, String), Map<String, Object?>>;

/// The key the bases of the running save travel under.
const Symbol _basesZoneKey = #ocptEditBases;

/// Run [body] with [bases] known to every `writeAndStamp` it makes, however deep in the services,
/// and answer what it answers. The bases of an enclosing call stay, [bases] winning over them.
Future<T> ocptRunWithEditBases<T>(OcptEditBases bases, Future<T> Function() body) {
  final outer = ocptCurrentEditBases();
  final merged = <(String, String), Map<String, Object?>>{
    if (outer != null) ...outer,
    for (final entry in bases.entries) entry.key: {...?outer?[entry.key], ...entry.value},
  };

  return runZoned(body, zoneValues: {_basesZoneKey: merged});
}

/// Get the bases the running save carries, or null when it carries none.
OcptEditBases? ocptCurrentEditBases() => Zone.current[_basesZoneKey] as OcptEditBases?;
