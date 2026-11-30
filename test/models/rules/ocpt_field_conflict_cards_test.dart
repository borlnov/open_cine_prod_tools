// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// Build a conflict row about the column [column] of the shot `shot-1`.
OcptFieldConflict _row(
  String id, {
  Object? loser = 'lost',
  Object? current = 'kept',
  int minute = 0,
  List<OcptConflictDecision> decisions = const [],
  OcptSyncConflictKind kind = OcptSyncConflictKind.fieldOverwritten,
  String column = 'framing',
}) => OcptFieldConflict(
  id: id,
  kind: kind,
  tableName: 'shots',
  rowId: 'shot-1',
  columnName: kind == OcptSyncConflictKind.editVersusDelete ? '' : column,
  mode: OcptWorkspaceMode.shotList,
  winnerValue: current,
  loserValue: loser,
  editedValues: const {},
  currentValue: current,
  isRowDeleted: false,
  winnerDeviceId: 'julie',
  winnerVersion: 2,
  loserDeviceId: 'own',
  loserVersion: 1,
  detectedAt: DateTime.utc(2026, 1, 1, 12, minute),
  decisions: decisions,
  verdict: ocptConflictVerdict(
    decisions,
    isInText: (outcome) => ocptDecodeFieldValue(outcome.outcomeText) == current,
  ),
);

/// Build a decision about the conflict [conflictId] that leaves [outcome].
OcptConflictDecision _decision(String conflictId, String outcome, {String device = 'own'}) =>
    OcptConflictDecision(
      id: 'd-$conflictId-$device-$outcome',
      conflictId: conflictId,
      choice: OcptConflictChoice.edit,
      outcomeText: ocptEncodeFieldValue(outcome),
      outcomeDigest: outcome,
      discardedText: '',
      deviceId: device,
      decidedAtMs: DateTime.utc(2026, 1, 1, 13).millisecondsSinceEpoch,
      revisionId: '',
      replacedIds: const [],
    );

/// Run the tests of the cards of conflicts about fields.
void main() {
  test('a chain of rows about one column is one card, the newest open values listed first', () {
    final cards = ocptFieldConflictCards([
      _row('a', loser: 'first', minute: 1),
      _row('b', loser: 'second', minute: 2),
      _row('c', loser: 'kept', minute: 3),
      _row('d', loser: 'second', minute: 4),
    ]);

    expect(cards, hasLength(1));
    expect(cards.single.id, 'd');
    expect([for (final other in cards.single.others) other.value], ['second', 'first']);
    expect(cards.single.isOpen, isTrue);
  });

  test('rows about two columns, or two objects, are two cards, oldest first', () {
    final cards = ocptFieldConflictCards([
      _row('b', column: 'sound', minute: 5),
      _row('a', column: 'framing', minute: 1),
    ]);

    expect([for (final card in cards) card.columnName], ['framing', 'sound']);
  });

  test('a card whose rows were all decided is not open and says who decided last', () {
    final card = ocptFieldConflictCards([
      _row('a', decisions: [_decision('a', 'kept')]),
    ]).single;

    expect(card.isOpen, isFalse);
    expect(card.lastDecision?.deviceId, 'own');
    expect(card.others, isEmpty);
  });

  test('decisions that disagree reopen the card and list their outcomes as candidates', () {
    final card = ocptFieldConflictCards([
      _row(
        'a',
        decisions: [
          _decision('a', 'kept', device: 'julie'),
          _decision('a', 'mine', device: 'own'),
          _decision('a', 'third', device: 'lea'),
        ],
      ),
    ]).single;

    expect(card.isReopened, isTrue);
    expect(card.isPresentKnown, isTrue);
    expect([for (final other in card.others) other.value], unorderedEquals(['mine', 'third']));
    expect(card.others.every((other) => other.decisionId != null), isTrue);
  });

  test('an edit that met a delete is one card per object with no other value', () {
    final card = ocptFieldConflictCards([
      _row('a', kind: OcptSyncConflictKind.editVersusDelete),
      _row('b', kind: OcptSyncConflictKind.editVersusDelete, minute: 2),
    ]).single;

    expect(card.isEditVersusDelete, isTrue);
    expect(card.others, isEmpty);
    expect(card.id, 'b');
  });
}
