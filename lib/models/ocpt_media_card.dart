// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// A physical card the crew holds in hand, as the on-set mode reads it.
///
/// A card carries no state: where it is and whether it may be reused are read from its latest reel
/// (`ocptMediaCardStateOf`).
class OcptMediaCard extends Equatable {
  /// The deterministic id of the card.
  final String id;

  /// What the card is the medium of: a camera or a sound recorder.
  final OcptRecordingDeviceKind kind;

  /// The label stuck on the card: "Carte 2".
  final String label;

  /// The fractional key ordering the card among the others.
  final String sortKey;

  /// Class constructor
  const OcptMediaCard({
    required this.id,
    required this.kind,
    required this.label,
    required this.sortKey,
  });

  /// Build an [OcptMediaCard] from its stored [row].
  factory OcptMediaCard.fromRow(OcptMediaCardRow row) =>
      OcptMediaCard(id: row.id, kind: row.kind, label: row.label, sortKey: row.sortKey);

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaCard(id: $id, kind: $kind, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, kind, label, sortKey];
}
