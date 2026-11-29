// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

/// Build a decision with the id [id] and the outcome [digest], replacing [replaces].
OcptConflictResolutionRecord _record(
  String id,
  String digest, {
  OcptConflictResolutionRecord? replaces,
  OcptConflictChoice choice = OcptConflictChoice.keep,
}) => OcptConflictResolutionRecord(
  id: id,
  replacesId: replaces?.id,
  ancestorIds: replaces == null ? const [] : ([...replaces.ancestorIds, replaces.id]..sort()),
  choice: choice,
  outcomeDigest: digest,
  resolvedText: '',
  deviceId: 'device-$id',
  resolvedAtMs: 1000,
);

/// Every result of merging [records] in any order and any bracketing.
Set<OcptConflictResolutionRecord?> _everyOutcome(List<OcptConflictResolutionRecord> records) {
  final outcomes = <OcptConflictResolutionRecord?>{};

  void permute(List<OcptConflictResolutionRecord> rest, List<OcptConflictResolutionRecord> done) {
    if (rest.isEmpty) {
      outcomes.add(
        done.skip(1).fold<OcptConflictResolutionRecord?>(done.first, ocptMergeConflictRecords),
      );
      if (done.length == 3) {
        outcomes.add(ocptMergeConflictRecords(done[0], ocptMergeConflictRecords(done[1], done[2])));
      }

      return;
    }
    for (var i = 0; i < rest.length; i++) {
      permute([...rest]..removeAt(i), [...done, rest[i]]);
    }
  }

  permute(records, []);

  return outcomes;
}

/// Run the tests of the merge of two decisions about a conflict.
void main() {
  group('ocptMergeConflictRecords', () {
    test('an open side leaves the other', () {
      final a = _record('a', 'd1');

      expect(ocptMergeConflictRecords(null, a), a);
      expect(ocptMergeConflictRecords(a, null), a);
      expect(ocptMergeConflictRecords(null, null), isNull);
    });

    test('an informed decision wins over the one it replaces', () {
      final a = _record('a', 'd1');
      final b = _record('b', 'd2', replaces: a);

      expect(ocptMergeConflictRecords(a, b), b);
      expect(ocptMergeConflictRecords(b, a), b);
    });

    test('two decisions with the same outcome close the conflict, the lowest id standing', () {
      final a = _record('a', 'd1');
      final b = _record('b', 'd1');

      final merged = ocptMergeConflictRecords(a, b)!;

      expect(merged.id, 'a');
      expect(merged.isResolved, isTrue);
      expect(ocptMergeConflictRecords(b, a), merged);
    });

    test('two different outcomes reopen the conflict the same way on both sides', () {
      final a = _record('a', 'd1');
      final b = _record('b', 'd2');

      final merged = ocptMergeConflictRecords(a, b)!;

      expect(merged.isResolved, isFalse);
      expect(merged.alternatives.map((alt) => alt.id), ['a', 'b']);
      expect(ocptMergeConflictRecords(b, a), merged);
      expect(ocptMergeConflictRecords(merged, a), merged);
      expect(ocptMergeConflictRecords(merged, merged), merged);
    });

    test('a decision that knows the reopening replaces it', () {
      final reopened = ocptMergeConflictRecords(_record('a', 'd1'), _record('b', 'd2'))!;
      final decided = _record('c', 'd3', replaces: reopened);

      expect(ocptMergeConflictRecords(reopened, decided), decided);
      expect(ocptMergeConflictRecords(decided, _record('a', 'd1')), decided);
      expect(ocptMergeConflictRecords(decided, _record('b', 'd2')), decided);
    });

    test('three concurrent decisions settle on one record in every order', () {
      final records = [_record('a', 'd1'), _record('b', 'd2'), _record('c', 'd1')];

      final outcomes = _everyOutcome(records);

      expect(outcomes, hasLength(1));
      expect(outcomes.single!.alternatives.map((alt) => alt.id), ['a', 'b']);
    });

    test('three decisions that agree settle on the lowest id in every order', () {
      final outcomes = _everyOutcome([_record('c', 'd1'), _record('a', 'd1'), _record('b', 'd1')]);

      expect(outcomes, hasLength(1));
      expect(outcomes.single!.id, 'a');
      expect(outcomes.single!.isResolved, isTrue);
    });

    test('a decision made knowing only part of the others reopens against the rest', () {
      final a = _record('a', 'd1');
      final b = _record('b', 'd2');
      final reopened = ocptMergeConflictRecords(a, b)!;
      final informed = _record('d', 'd3', replaces: reopened);
      final unaware = _record('c', 'd4');

      final outcomes = _everyOutcome([a, b, informed, unaware]);

      expect(outcomes, hasLength(1));
      expect(outcomes.single!.isResolved, isFalse);
      expect(outcomes.single!.alternatives.map((alt) => alt.id), ['c', 'd']);
    });

    test('a decision that replaces another one stays above the siblings it knew', () {
      final a = _record('a', 'd1');
      final b = _record('b', 'd2');
      final informed = _record('e', 'd5', replaces: a);

      final outcomes = _everyOutcome([a, b, informed]);

      expect(outcomes, hasLength(1));
      expect(outcomes.single!.alternatives.map((alt) => alt.id), ['b', 'e']);
    });

    test('a record survives the round trip through its column', () {
      final reopened = ocptMergeConflictRecords(_record('a', 'd1'), _record('b', 'd2'))!;

      expect(OcptConflictResolutionRecord.tryParse(reopened.encode()), reopened);
      expect(OcptConflictResolutionRecord.tryParse('not json'), isNull);
      expect(OcptConflictResolutionRecord.tryParse(null), isNull);
    });
  });
}
