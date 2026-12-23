// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';

/// How many sequences after the current one a trade prepares for.
const int ocptOnSetPrepSequenceCount = 2;

/// The categories of breakdown element the set decoration, props and effects department prepares.
const ocptOnSetSetAndPropsCategories = [
  OcptElementCategory.prop,
  OcptElementCategory.setDressing,
  OcptElementCategory.vehicle,
  OcptElementCategory.animal,
  OcptElementCategory.specialEquipment,
];

/// The categories of breakdown element the production and the unit manager bring.
const ocptOnSetProductionCategories = [
  OcptElementCategory.production,
  OcptElementCategory.catering,
  OcptElementCategory.vehicle,
];

/// The categories of breakdown element the hair, make-up and costume department prepares.
const ocptOnSetHairMakeUpCostumeCategories = [
  OcptElementCategory.costume,
  OcptElementCategory.makeup,
];

/// One breakdown element a sequence needs, with what that sequence alone says about it.
class OcptOnSetPrepItem extends Equatable {
  /// The id of the element.
  final String elementId;

  /// The name of the element.
  final String name;

  /// The category of the element.
  final OcptElementCategory category;

  /// How many the sequence needs: its own quantity when it gave one, the element's otherwise.
  final String quantity;

  /// The note the sequence gave the element.
  final String notes;

  /// Class constructor
  const OcptOnSetPrepItem({
    required this.elementId,
    required this.name,
    required this.category,
    required this.quantity,
    required this.notes,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [elementId, name, category, quantity, notes];
}

/// A character present in a sequence and the costumes and make-up the breakdown gives it.
class OcptOnSetPrepCharacter extends Equatable {
  /// The id of the role.
  final String roleId;

  /// The name of the character.
  final String name;

  /// The costume and make-up elements of the sequence the character wears or is made up with.
  final List<OcptOnSetPrepItem> items;

  /// Class constructor
  const OcptOnSetPrepCharacter({required this.roleId, required this.name, required this.items});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [roleId, name, items];
}

/// What the breakdown plans for one sequence that follows the current shot.
class OcptOnSetPrepSequence extends Equatable {
  /// The id of the sequence.
  final String sceneId;

  /// The number of the sequence, as the screenplay shows it.
  final String number;

  /// The heading of the sequence.
  final String heading;

  /// Every element the sequence needs, in the order of the breakdown.
  final List<OcptOnSetPrepItem> items;

  /// The characters present in the sequence, in the order its shots name them, each with its
  /// costume and make-up.
  final List<OcptOnSetPrepCharacter> characters;

  /// The costume and make-up elements of the sequence no present character is linked to.
  final List<OcptOnSetPrepItem> unassignedItems;

  /// Class constructor
  const OcptOnSetPrepSequence({
    required this.sceneId,
    required this.number,
    required this.heading,
    required this.items,
    required this.characters,
    required this.unassignedItems,
  });

  /// Get the elements of the sequence that belong to one of [categories], in the order of the
  /// breakdown.
  List<OcptOnSetPrepItem> itemsOf(Iterable<OcptElementCategory> categories) => [
    for (final item in items)
      if (categories.contains(item.category)) item,
  ];

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sceneId, number, heading, items, characters, unassignedItems];
}

/// A block of the day that is not a shot and that the crew wants the hour of.
class OcptOnSetPrepBlock extends Equatable {
  /// The minute of the day the block starts at, or null when the timeline could not place it.
  final int? startMinute;

  /// The label the schedule gave the block, empty when it gave none.
  final String label;

  /// The id of the location the block leads to, for a move, or null.
  final String? locationId;

  /// Class constructor
  const OcptOnSetPrepBlock({
    required this.startMinute,
    required this.label,
    required this.locationId,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [startMinute, label, locationId];
}

/// What a trade prepares for the rest of the day: the sequence of the current shot, the sequences
/// that follow it and the next blocks of the day that are not shots.
class OcptOnSetPrep extends Equatable {
  /// The prep of a day with nothing ahead.
  static const empty = OcptOnSetPrep(sequences: [], nextMeal: null, nextTravel: null, wrap: null);

  /// The sequence of the current shot, whole, since the breakdown links an element to a sequence
  /// and not to a shot, even when the day does not schedule that shot, or null when no shot is
  /// current or the shot has no sequence.
  final OcptOnSetPrepSequence? current;

  /// The sequences that follow, the next one first, at most [ocptOnSetPrepSequenceCount]. The
  /// current shot's own is never among them.
  final List<OcptOnSetPrepSequence> sequences;

  /// The next meal of the day, or null when none is left.
  final OcptOnSetPrepBlock? nextMeal;

  /// The next move, with the location it leads to, or null when none is left.
  final OcptOnSetPrepBlock? nextTravel;

  /// The wrap of the day, or null when none is left.
  final OcptOnSetPrepBlock? wrap;

  /// Class constructor
  const OcptOnSetPrep({
    this.current,
    required this.sequences,
    required this.nextMeal,
    required this.nextTravel,
    required this.wrap,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [current, sequences, nextMeal, nextTravel, wrap];
}

/// Read what the day [lines] leave to prepare after the shot [currentShotId] (the first line when
/// it is null or no longer on the day).
///
/// **The current sequence** is the one of the current shot ([currentSceneId], its sequence, whether
/// or not the shot is among the day's [lines]: the banner shows it all the same), read whole:
/// [OcptOnSetPrep.current] is null with no current shot or when the shot has no sequence the shot
/// lists still have.
///
/// **The following sequences** are the sequences of the shot lines after the current shot, in the
/// order the schedule runs them, each once and never the current shot's own: the next one then the
/// one after it. With no current shot, or one the day does not hold, the day's first sequence is
/// the next one. A sequence the shot
/// lists no longer have ([sequenceBySceneId]) is skipped.
///
/// **What each needs** comes from the breakdown [elements]: the elements whose scene links name the
/// sequence. A costume or make-up element goes under the present character it is linked to through
/// the roles, [OcptOnSetPrepSequence.unassignedItems] when none is.
///
/// **The next blocks** are the first meal, the first move and the first wrap after the current
/// shot. A move leads to the location of the slot that follows its own, its own slot's location
/// when the next slot has none ([blocks] and [slots] are the day's).
OcptOnSetPrep ocptOnSetPrep({
  required List<OcptOnSetLine> lines,
  required String? currentShotId,
  required String? currentSceneId,
  required Map<String, OcptSceneShotSequence> sequenceBySceneId,
  required List<OcptElement> elements,
  required List<OcptShootingDayBlock> blocks,
  required List<OcptShootingSlot> slots,
}) {
  final currentIndex = lines.indexWhere(
    (line) => line is OcptOnSetShotLine && line.shot.id == currentShotId,
  );
  final after = lines.sublist(currentIndex + 1);
  final currentSequence = currentSceneId == null ? null : sequenceBySceneId[currentSceneId];

  final seen = <String?>{currentSceneId};
  final sequences = <OcptOnSetPrepSequence>[];
  for (final line in after) {
    if (sequences.length >= ocptOnSetPrepSequenceCount) {
      break;
    }

    if (line is! OcptOnSetShotLine) {
      continue;
    }

    final sceneId = line.shot.sceneId;
    final sequence = sceneId == null ? null : sequenceBySceneId[sceneId];
    if (sequence != null && seen.add(sceneId)) {
      sequences.add(_prepSequenceOf(sequence, elements));
    }
  }

  return OcptOnSetPrep(
    current: currentSequence == null ? null : _prepSequenceOf(currentSequence, elements),
    sequences: sequences,
    nextMeal: _firstBlockOf(after, OcptShootingBlockKind.meal, blocks, slots, isMove: false),
    nextTravel: _firstBlockOf(after, OcptShootingBlockKind.travel, blocks, slots, isMove: true),
    wrap: _firstBlockOf(after, OcptShootingBlockKind.wrap, blocks, slots, isMove: false),
  );
}

/// Build what the breakdown plans for [sequence] from [elements].
OcptOnSetPrepSequence _prepSequenceOf(OcptSceneShotSequence sequence, List<OcptElement> elements) {
  final items = <OcptOnSetPrepItem>[];
  final roleIdsByElementId = <String, Set<String>>{};
  for (final element in elements) {
    for (final link in element.sceneLinks) {
      if (link.sceneId == sequence.sceneId) {
        items.add(
          OcptOnSetPrepItem(
            elementId: element.id,
            name: element.name,
            category: element.category,
            quantity: link.quantity.trim().isEmpty ? element.quantity.trim() : link.quantity.trim(),
            notes: link.notes.trim(),
          ),
        );
        roleIdsByElementId[element.id] = {for (final role in element.roleLinks) role.roleId};
        break;
      }
    }
  }

  final present = ocptOnSetSequenceCharacters(
    sequence: sequence,
    notes: const [],
    nameOfRole: (_) => null,
  );
  final assigned = <String>{};
  final characters = <OcptOnSetPrepCharacter>[];
  for (final character in present) {
    final worn = [
      for (final item in items)
        if (ocptOnSetHairMakeUpCostumeCategories.contains(item.category) &&
            (roleIdsByElementId[item.elementId]?.contains(character.roleId) ?? false))
          item,
    ];
    assigned.addAll(worn.map((item) => item.elementId));
    characters.add(
      OcptOnSetPrepCharacter(roleId: character.roleId, name: character.name, items: worn),
    );
  }

  return OcptOnSetPrepSequence(
    sceneId: sequence.sceneId,
    number: sequence.displaySceneNumber,
    heading: sequence.heading,
    items: items,
    characters: characters,
    unassignedItems: [
      for (final item in items)
        if (ocptOnSetHairMakeUpCostumeCategories.contains(item.category) &&
            !assigned.contains(item.elementId))
          item,
    ],
  );
}

/// Get the first line of [after] whose block is of [kind], as a prep block, or null.
OcptOnSetPrepBlock? _firstBlockOf(
  List<OcptOnSetLine> after,
  OcptShootingBlockKind kind,
  List<OcptShootingDayBlock> blocks,
  List<OcptShootingSlot> slots, {
  required bool isMove,
}) {
  for (var index = 0; index < after.length; index++) {
    final line = after[index];
    if (line is! OcptOnSetOtherLine || line.kind != kind) {
      continue;
    }

    return OcptOnSetPrepBlock(
      startMinute: line.startMinute,
      label: line.label,
      locationId: isMove ? _destinationOf(after, index, blocks, slots) : null,
    );
  }

  return null;
}

/// Get the id of the location the move at [index] of [after] leads to: the first location found
/// from the slot of the first line sitting in another slot, failing that from its own slot.
String? _destinationOf(
  List<OcptOnSetLine> after,
  int index,
  List<OcptShootingDayBlock> blocks,
  List<OcptShootingSlot> slots,
) {
  final slotIdByBlockId = {for (final block in blocks) block.id: block.slotId};
  final ownSlotId = slotIdByBlockId[after[index].blockId];
  String? locationOf(String? slotId) {
    for (final slot in slots) {
      if (slot.id == slotId) {
        return slot.locationId;
      }
    }

    return null;
  }

  for (var next = index + 1; next < after.length; next++) {
    final slotId = slotIdByBlockId[after[next].blockId];
    if (slotId != null && slotId != ownSlotId) {
      final destination = locationOf(slotId);
      if (destination != null) {
        return destination;
      }
      break;
    }
  }

  return locationOf(ownSlotId);
}
