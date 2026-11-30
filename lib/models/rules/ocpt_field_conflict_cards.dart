// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';

/// Get the cards [conflicts] come to: one per column of an object (or per object, for an edit that
/// met a delete), however many rows a chain of merges left, oldest first.
List<OcptFieldConflictCard> ocptFieldConflictCards(Iterable<OcptFieldConflict> conflicts) {
  final byKey = <String, List<OcptFieldConflict>>{};
  for (final conflict in conflicts) {
    byKey
        .putIfAbsent(
          '${conflict.kind.name}/${conflict.tableName}/${conflict.rowId}/${conflict.columnName}',
          () => [],
        )
        .add(conflict);
  }

  final cards = [for (final rows in byKey.values) _cardOf(rows..sort(_byNewest))]
    ..sort((a, b) => a.head.detectedAt.compareTo(b.head.detectedAt));

  return cards;
}

/// Compare two rows, the newest first, the id breaking a tie so that every replica agrees.
///
/// The rows of an edit that met a delete are ordered by the version of the edit they tell of, which
/// every replica holds alike, and not by the moment this replica detected them, which depends on
/// the order its pulls came in.
int _byNewest(OcptFieldConflict a, OcptFieldConflict b) {
  if (a.isEditVersusDelete && b.isEditVersusDelete) {
    final byVersion = b.loserVersion.compareTo(a.loserVersion);
    if (byVersion != 0) {
      return byVersion;
    }
    final byDevice = b.loserDeviceId.compareTo(a.loserDeviceId);

    return byDevice != 0 ? byDevice : a.id.compareTo(b.id);
  }
  final byTime = b.detectedAt.compareTo(a.detectedAt);

  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

/// Get the card of [rows], the newest first, all about the same value of the same object.
OcptFieldConflictCard _cardOf(List<OcptFieldConflict> rows) {
  final open = [
    for (final row in rows)
      if (row.isOpen) row,
  ];
  final others = <OcptFieldVersion>[];
  final seen = <String>{};
  void add(OcptFieldVersion version, Object? current) {
    final key = ocptEncodeFieldValue(version.value);
    if (!ocptSameFieldValue(version.value, current) && seen.add(key)) {
      others.add(version);
    }
  }

  if (!rows.first.isEditVersusDelete) {
    final current = rows.first.currentValue;
    for (final row in open) {
      if (row.verdict.phase == OcptConflictPhase.reopened) {
        for (final candidate in row.verdict.candidates) {
          add(
            OcptFieldVersion(
              conflictId: row.id,
              decisionId: candidate.id,
              value: ocptDecodeFieldValue(candidate.outcomeText),
              deviceId: candidate.deviceId,
              at: candidate.decidedAt,
            ),
            current,
          );
        }
      } else {
        add(
          OcptFieldVersion(
            conflictId: row.id,
            value: row.loserValue,
            deviceId: row.loserDeviceId,
            at: row.detectedAt,
          ),
          current,
        );
      }
    }
  }

  return OcptFieldConflictCard(conflicts: rows, others: others);
}
