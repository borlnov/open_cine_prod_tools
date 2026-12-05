// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';

/// Group the open cards of [cards] under every live object they are about or sit inside, by
/// [ocptPlaceKey]: an object is marked with the conflicts of what it contains, so a row of a list
/// that shows a container (a sequence, a shot, a person, a day) tells of a conflict about
/// something it holds that has no row of its own there.
///
/// [places] is where the objects stand. An object that is deleted, or that the replica does not
/// hold, is never a key: nothing marks a deleted object, its nearest live container carries the
/// mark instead. A card whose place is not known marks its own object only. The cards of a key are
/// in the order of [cards], none of them twice.
Map<String, List<OcptFieldConflictCard>> ocptConflictRollUp(
  Iterable<OcptFieldConflictCard> cards,
  Map<String, OcptObjectPlace> places,
) {
  final rolled = <String, List<OcptFieldConflictCard>>{};
  for (final card in cards) {
    if (!card.isOpen) {
      continue;
    }

    final place = places[ocptPlaceKey(card.tableName, card.rowId)];
    final keys = place == null
        ? [ocptPlaceKey(card.tableName, card.rowId)]
        : [
            for (final step in place.steps)
              if (!step.isDeleted && !step.isMissing) ocptPlaceKey(step.tableName, step.rowId),
          ];
    for (final key in keys.toSet()) {
      rolled.putIfAbsent(key, () => []).add(card);
    }
  }

  return rolled;
}
