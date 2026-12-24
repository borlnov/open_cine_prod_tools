// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// Build a breakdown element needed by the sequences [sceneIds], worn by the roles [roleIds].
OcptElement _element(
  String id,
  OcptElementCategory category, {
  List<String> sceneIds = const [],
  List<String> roleIds = const [],
  String quantity = '1',
  String sceneQuantity = '',
  String notes = '',
}) => OcptElement(
  id: id,
  category: category,
  subCategory: '',
  name: 'Element $id',
  code: '',
  quantity: quantity,
  sourceKind: OcptElementSourceKind.owned,
  status: OcptElementStatus.toFind,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
  isSecured: false,
  isReadyForShoot: false,
  isReturned: false,
  returnDate: null,
  returnMinute: null,
  cost: null,
  purposeNotes: '',
  notes: '',
  photoAssetId: null,
  photo: null,
  sceneLinks: [
    for (final sceneId in sceneIds)
      OcptSceneElementLink(
        id: 'link-$id-$sceneId',
        sceneId: sceneId,
        quantity: sceneQuantity,
        notes: notes,
      ),
  ],
  roleLinks: [
    for (final roleId in roleIds)
      OcptRoleElementLink(id: 'rl-$id-$roleId', roleId: roleId, notes: ''),
  ],
);

/// Build a block of the day in the slot [slotId].
OcptShootingDayBlock _block(String id, String slotId, OcptShootingBlockKind kind) =>
    OcptShootingDayBlock(
      id: id,
      shootingDayId: 'day-1',
      slotId: slotId,
      kind: kind,
      shotId: null,
      sceneId: null,
      candidates: const [],
      label: '',
      durationMinutes: 30,
      anchorMinute: null,
      notes: '',
      crewNote: '',
    );

/// Build a slot held at [locationId].
OcptShootingSlot _slot(String id, String? locationId) => OcptShootingSlot(
  id: id,
  shootingDayId: 'day-1',
  label: '',
  locationId: locationId,
  setId: null,
  anchorEdge: OcptShootingSlotAnchorEdge.start,
  anchorMinute: null,
  anchorSlotId: null,
  notes: '',
  crew: const [],
  cast: const [],
  guests: const [],
);

/// Run the tests of the preparation rule.
void main() {
  final shotA = onSetRuleShot(id: 'a', roleIds: ['sam'], characters: ['Sam']);
  final shotB = onSetRuleShot(
    id: 'b',
    sceneId: 'scene-2',
    roleIds: ['sam', 'lea'],
    characters: ['Sam', 'Léa'],
  );
  final shotB2 = onSetRuleShot(id: 'b2', sceneId: 'scene-2');
  final shotC = onSetRuleShot(id: 'c', sceneId: 'scene-3');
  final shotD = onSetRuleShot(id: 'd', sceneId: 'scene-4');
  final sequences = {
    'scene-1': onSetRuleSequence(
      sceneId: 'scene-1',
      number: '1',
      heading: 'INT. A',
      charStart: 0,
      charEnd: 1,
      shots: [shotA],
    ),
    'scene-2': onSetRuleSequence(
      sceneId: 'scene-2',
      number: '2',
      heading: 'EXT. B',
      charStart: 0,
      charEnd: 1,
      shots: [shotB, shotB2],
    ),
    'scene-3': onSetRuleSequence(
      sceneId: 'scene-3',
      number: '3',
      heading: 'INT. C',
      charStart: 0,
      charEnd: 1,
      shots: [shotC],
    ),
    'scene-4': onSetRuleSequence(
      sceneId: 'scene-4',
      number: '4',
      heading: 'INT. D',
      charStart: 0,
      charEnd: 1,
      shots: [shotD],
    ),
  };
  OcptOnSetLine shotLine(OcptShot shot, int minute) =>
      OcptOnSetShotLine(blockId: 'blk-${shot.id}', startMinute: minute, shot: shot);
  OcptOnSetLine other(String id, OcptShootingBlockKind kind, int minute) =>
      OcptOnSetOtherLine(blockId: id, startMinute: minute, kind: kind, label: '');
  final lines = [
    shotLine(shotA, 480),
    shotLine(shotB, 520),
    shotLine(shotB2, 540),
    other('meal', OcptShootingBlockKind.meal, 780),
    shotLine(shotC, 840),
    other('move', OcptShootingBlockKind.travel, 930),
    shotLine(shotD, 960),
    other('wrap', OcptShootingBlockKind.wrap, 1140),
  ];
  final blocks = [
    _block('blk-a', 'slot-1', OcptShootingBlockKind.shot),
    _block('blk-b', 'slot-1', OcptShootingBlockKind.shot),
    _block('blk-b2', 'slot-1', OcptShootingBlockKind.shot),
    _block('meal', 'slot-1', OcptShootingBlockKind.meal),
    _block('blk-c', 'slot-1', OcptShootingBlockKind.shot),
    _block('move', 'slot-1', OcptShootingBlockKind.travel),
    _block('blk-d', 'slot-2', OcptShootingBlockKind.shot),
    _block('wrap', 'slot-2', OcptShootingBlockKind.wrap),
  ];
  final slots = [_slot('slot-1', 'loc-gare'), _slot('slot-2', 'loc-ferme')];
  final elements = [
    _element('hat', OcptElementCategory.prop, sceneIds: ['scene-2'], notes: 'Red', quantity: '2'),
    _element('van', OcptElementCategory.vehicle, sceneIds: ['scene-2', 'scene-3']),
    _element('coat', OcptElementCategory.costume, sceneIds: ['scene-2'], roleIds: ['sam']),
    _element(
      'scar',
      OcptElementCategory.makeup,
      sceneIds: ['scene-2'],
      roleIds: ['lea'],
      sceneQuantity: '3',
    ),
    _element('crowd', OcptElementCategory.costume, sceneIds: ['scene-2']),
    _element('lunch', OcptElementCategory.catering, sceneIds: ['scene-3']),
    _element('elsewhere', OcptElementCategory.prop, sceneIds: ['scene-9']),
  ];

  final sceneOfShot = {
    for (final shot in [shotA, shotB, shotB2, shotC, shotD]) shot.id: shot.sceneId,
  };
  OcptOnSetPrep prepAfter(String? currentShotId, {String? offDayScene}) => ocptOnSetPrep(
    lines: lines,
    currentShotId: currentShotId,
    currentSceneId: offDayScene ?? sceneOfShot[currentShotId],
    sequenceBySceneId: sequences,
    elements: elements,
    blocks: blocks,
    slots: slots,
  );

  group('the current sequence', () {
    test('is the whole sequence of the current shot, with what the breakdown holds for it', () {
      final prep = prepAfter('b');

      expect(prep.current?.sceneId, 'scene-2');
      expect(prep.current?.number, '2');
      expect([
        for (final item in prep.current!.items) item.elementId,
      ], containsAll(['hat', 'coat', 'scar']));
      expect([for (final s in prep.sequences) s.sceneId], ['scene-3', 'scene-4']);
    });

    test('is the first sequence of the day for its first shot, which the next ones skip', () {
      final prep = prepAfter('a');

      expect(prep.current?.sceneId, 'scene-1');
      expect([for (final s in prep.sequences) s.sceneId], ['scene-2', 'scene-3']);
    });

    test('is none when no shot is current', () {
      expect(prepAfter(null).current, isNull);
    });

    test('is the sequence of a current shot the day does not schedule, which none repeats', () {
      final prep = prepAfter('gone', offDayScene: 'scene-3');

      expect(prep.current?.sceneId, 'scene-3');
      expect([for (final s in prep.sequences) s.sceneId], ['scene-1', 'scene-2']);
    });

    test('is none for a current shot whose sequence the shot lists no longer have', () {
      expect(prepAfter('gone', offDayScene: 'scene-9').current, isNull);
    });

    test('is still there after the last shot of the day, with none following', () {
      final prep = prepAfter('d');

      expect(prep.current?.sceneId, 'scene-4');
      expect(prep.sequences, isEmpty);
    });
  });

  group('the following sequences', () {
    test('are the next two sequences after the current shot, never its own', () {
      final prep = prepAfter('a');

      expect([for (final s in prep.sequences) s.sceneId], ['scene-2', 'scene-3']);
      expect(prep.sequences.first.number, '2');
      expect(prep.sequences.first.heading, 'EXT. B');
    });

    test('skip the rest of the current sequence', () {
      final prep = prepAfter('b');

      expect([for (final s in prep.sequences) s.sceneId], ['scene-3', 'scene-4']);
    });

    test('start from the first sequence of the day when no shot is current', () {
      expect([for (final s in prepAfter(null).sequences) s.sceneId], ['scene-1', 'scene-2']);
      expect([for (final s in prepAfter('gone').sequences) s.sceneId], ['scene-1', 'scene-2']);
    });

    test('are fewer than two near the end of the day, and none after the last shot', () {
      expect([for (final s in prepAfter('c').sequences) s.sceneId], ['scene-4']);
      expect(prepAfter('d').sequences, isEmpty);
    });
  });

  group('the elements of a sequence', () {
    test('keep the quantity of the sequence over the one of the element, and its note', () {
      final sequence = prepAfter('a').sequences.first;

      final hat = sequence.items.firstWhere((item) => item.elementId == 'hat');
      expect(hat.quantity, '2');
      expect(hat.notes, 'Red');
      expect(sequence.items.firstWhere((item) => item.elementId == 'scar').quantity, '3');
    });

    test('read only what the sequence is linked to, by category', () {
      final sequence = prepAfter('a').sequences.first;

      expect(
        [for (final item in sequence.itemsOf(ocptOnSetSetAndPropsCategories)) item.elementId],
        ['hat', 'van'],
      );
      expect(
        [for (final item in sequence.itemsOf(ocptOnSetProductionCategories)) item.elementId],
        ['van'],
      );
      expect(prepAfter('a').sequences.last.itemsOf(ocptOnSetProductionCategories).length, 2);
    });

    test('give each present character its costumes and make-up, the rest going apart', () {
      final sequence = prepAfter('a').sequences.first;

      expect([for (final c in sequence.characters) c.name], ['Sam', 'Léa']);
      expect([for (final i in sequence.characters.first.items) i.elementId], ['coat']);
      expect([for (final i in sequence.characters.last.items) i.elementId], ['scar']);
      expect([for (final i in sequence.unassignedItems) i.elementId], ['crowd']);
    });

    test('are empty for a sequence the breakdown does not mention', () {
      final sequence = prepAfter('c').sequences.single;

      expect(sequence.items, isEmpty);
      expect(sequence.characters, isEmpty);
    });
  });

  group('the next blocks', () {
    test('are the first meal, move and wrap after the current shot, with their hour', () {
      final prep = prepAfter('a');

      expect(prep.nextMeal?.startMinute, 780);
      expect(prep.nextTravel?.startMinute, 930);
      expect(prep.wrap?.startMinute, 1140);
    });

    test('lead a move to the location of the next slot', () {
      expect(prepAfter('a').nextTravel?.locationId, 'loc-ferme');
    });

    test('fall back to the location of the slot of the move itself', () {
      final prep = ocptOnSetPrep(
        lines: lines,
        currentShotId: 'a',
        currentSceneId: shotA.sceneId,
        sequenceBySceneId: sequences,
        elements: elements,
        blocks: blocks,
        slots: [_slot('slot-1', 'loc-gare'), _slot('slot-2', null)],
      );

      expect(prep.nextTravel?.locationId, 'loc-gare');
    });

    test('leave out what is behind the current shot', () {
      final prep = prepAfter('d');

      expect(prep.nextMeal, isNull);
      expect(prep.nextTravel, isNull);
      expect(prep.wrap?.startMinute, 1140);
    });

    test('start from the top of the day when no shot is current', () {
      expect(prepAfter(null).nextMeal?.startMinute, 780);
    });
  });
}
