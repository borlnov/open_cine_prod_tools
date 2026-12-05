// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';

/// A live row a consistency rule compares: its key, the device that first wrote it (empty when
/// none is known) and the columns the rule reads, by name, as the row holds them.
typedef OcptAlertRow = ({OcptRowKey row, String creatorDeviceId, Map<String, String> fields});

/// What `ocptComputeConsistencyAlerts` reads: the rows a service selected from a project, nothing
/// else, so that the rules run with no database.
class OcptConsistencySnapshot {
  /// A snapshot of nothing.
  static const empty = OcptConsistencySnapshot();

  /// The live people (`firstName`, `lastName`, `email`, `phone`).
  final List<OcptAlertRow> people;

  /// The live locations (`name`, `city`).
  final List<OcptAlertRow> locations;

  /// The live sets (`locationId`, `name`).
  final List<OcptAlertRow> sets;

  /// The live elements (`category`, `name`).
  final List<OcptAlertRow> elements;

  /// The live roles added by hand (`name`).
  final List<OcptAlertRow> roles;

  /// The live cash entries (`debit`, `credit`, in cents).
  final List<OcptAlertRow> entries;

  /// The live rows that hold a window (`start`, `end`, in milliseconds since the epoch; an empty
  /// `end` is a window that is not closed).
  final List<OcptAlertRow> windows;

  /// The live commitments that name a line (`posteId`, `linePosteId`, `lineId`).
  final List<OcptAlertRow> commitments;

  /// Get every row of the snapshot, whatever it was read for.
  Iterable<OcptAlertRow> get allRows => [
    ...people,
    ...locations,
    ...sets,
    ...elements,
    ...roles,
    ...entries,
    ...windows,
    ...commitments,
  ];

  /// Class constructor
  const OcptConsistencySnapshot({
    this.people = const [],
    this.locations = const [],
    this.sets = const [],
    this.elements = const [],
    this.roles = const [],
    this.entries = const [],
    this.windows = const [],
    this.commitments = const [],
  });
}
