// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_roll_up.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../ui/pages/workspace/widgets/ocpt_conflicts_test_doubles.dart';

/// The place of a storyboard panel inside a shot of a scene of an episode.
OcptObjectPlace _panelPlace({bool isShotDeleted = false, bool isPanelDeleted = false}) =>
    OcptObjectPlace(
      tableName: 'storyboard_panels',
      rowId: 'panel-1',
      steps: [
        const OcptPlaceStep(tableName: 'screenplays', rowId: 'ep-1'),
        const OcptPlaceStep(tableName: 'scenes', rowId: 'scene-1'),
        OcptPlaceStep(tableName: 'shots', rowId: 'shot-1', isDeleted: isShotDeleted),
        OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'panel-1', isDeleted: isPanelDeleted),
      ],
    );

/// Run the tests of the roll-up of conflicts under their containers.
void main() {
  test('a card marks its object and every container above it', () {
    final cards = ocptFieldConflictCards([
      testFieldRow(table: 'storyboard_panels', rowId: 'panel-1', column: 'text'),
    ]);

    final rolled = ocptConflictRollUp(cards, {'storyboard_panels/panel-1': _panelPlace()});

    expect(
      rolled.keys,
      unorderedEquals([
        'screenplays/ep-1',
        'scenes/scene-1',
        'shots/shot-1',
        'storyboard_panels/panel-1',
      ]),
    );
    expect(rolled['shots/shot-1'], hasLength(1));
  });

  test('a card whose place is unknown marks its own object only', () {
    final cards = ocptFieldConflictCards([testFieldRow(rowId: 'shot-9')]);

    expect(ocptConflictRollUp(cards, const {}).keys, ['shots/shot-9']);
  });

  test('a deleted object is never marked, its nearest live container is', () {
    final cards = ocptFieldConflictCards([
      testFieldRow(
        table: 'storyboard_panels',
        rowId: 'panel-1',
        kind: OcptSyncConflictKind.editVersusDelete,
      ),
    ]);

    final rolled = ocptConflictRollUp(cards, {
      'storyboard_panels/panel-1': _panelPlace(isPanelDeleted: true),
    });

    expect(rolled.containsKey('storyboard_panels/panel-1'), isFalse);
    expect(rolled['shots/shot-1'], hasLength(1));
  });

  test('a deleted container is skipped and the live ones above it are kept', () {
    final cards = ocptFieldConflictCards([
      testFieldRow(table: 'storyboard_panels', rowId: 'panel-1', column: 'text'),
    ]);

    final rolled = ocptConflictRollUp(cards, {
      'storyboard_panels/panel-1': _panelPlace(isShotDeleted: true),
    });

    expect(rolled.containsKey('shots/shot-1'), isFalse);
    expect(rolled.containsKey('scenes/scene-1'), isTrue);
  });

  test('two cards of one object are both under it, each once', () {
    final cards = ocptFieldConflictCards([
      testFieldRow(),
      testFieldRow(id: 'other', column: 'sound'),
    ]);

    final rolled = ocptConflictRollUp(cards, const {});

    expect(rolled['shots/shot-1'], hasLength(2));
  });
}
