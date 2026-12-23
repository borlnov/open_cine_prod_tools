// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// Build a live take of [shotId].
OcptTake _take(String shotId, int number, {String dayId = 'day-1'}) => OcptTake(
  id: '$shotId-$number',
  shotId: shotId,
  takeNumber: number,
  shootingDayId: dayId,
  verdict: OcptTakeVerdict.undecided,
  isCircled: false,
  isMos: false,
  durationMs: null,
  recordedAt: DateTime.utc(2026, 12),
);

/// Run the tests of the pending take rules.
void main() {
  group('ocptPendingTakeTarget', () {
    final live = onSetRuleShot(id: 'shot-1');

    test('is the first take of the shot being shot while it has none', () {
      final target = ocptPendingTakeTarget(
        liveShot: live,
        dayId: 'day-1',
        liveTakes: const [],
        isReadOnly: false,
      );

      expect(target?.shot.id, 'shot-1');
      expect(target?.takeNumber, 1);
      expect(target?.dayId, 'day-1');
    });

    test('carries the number the person asked to skip to', () {
      final target = ocptPendingTakeTarget(
        liveShot: live,
        dayId: 'day-1',
        liveTakes: const [],
        isReadOnly: false,
        askedNumber: 5,
      );

      expect(target?.takeNumber, 5);
    });

    test('is none once the shot has a take', () {
      expect(
        ocptPendingTakeTarget(
          liveShot: live,
          dayId: 'day-1',
          liveTakes: [_take('shot-1', 1)],
          isReadOnly: false,
        ),
        isNull,
      );
    });

    test('is none without a shot being shot or without a day', () {
      expect(
        ocptPendingTakeTarget(
          liveShot: null,
          dayId: 'day-1',
          liveTakes: const [],
          isReadOnly: false,
        ),
        isNull,
      );
      expect(
        ocptPendingTakeTarget(liveShot: live, dayId: null, liveTakes: const [], isReadOnly: false),
        isNull,
      );
    });

    test('is none for a validated shot, which behaves as before', () {
      expect(
        ocptPendingTakeTarget(
          liveShot: onSetRuleShot(id: 'shot-1', status: OcptShotStatus.shot),
          dayId: 'day-1',
          liveTakes: const [],
          isReadOnly: false,
        ),
        isNull,
      );
    });

    test('is none under a read-only preview', () {
      expect(
        ocptPendingTakeTarget(
          liveShot: live,
          dayId: 'day-1',
          liveTakes: const [],
          isReadOnly: true,
        ),
        isNull,
      );
    });
  });

  group('ocptOnSetFirstShotToShoot', () {
    OcptOnSetShotLine line(String id, {OcptShotStatus status = OcptShotStatus.toShoot}) =>
        OcptOnSetShotLine(
          blockId: 'blk-$id',
          startMinute: null,
          shot: onSetRuleShot(id: id, status: status),
        );

    OcptTake takeOn(String shotId, String dayId) => _take(shotId, 1, dayId: dayId);

    test('is the first shot of the day neither validated nor to redo', () {
      final first = ocptOnSetFirstShotToShoot(
        lines: [
          line('a', status: OcptShotStatus.shot),
          line('b'),
          line('c'),
        ],
        takesByShotId: const {},
        dayId: 'day-2',
      );

      expect(first?.id, 'b');
    });

    test('skips a shot that already has takes made on this day', () {
      final first = ocptOnSetFirstShotToShoot(
        lines: [line('a'), line('b')],
        takesByShotId: {
          'a': [takeOn('a', 'day-2')],
        },
        dayId: 'day-2',
      );

      expect(first?.id, 'b');
    });

    test('offers a shot carried over from an earlier day although it has takes', () {
      final first = ocptOnSetFirstShotToShoot(
        lines: [line('a'), line('b')],
        takesByShotId: {
          'a': [takeOn('a', 'day-1')],
        },
        dayId: 'day-2',
      );

      expect(first?.id, 'a');
    });

    test('falls back to the first shot to redo when nothing else is left', () {
      final first = ocptOnSetFirstShotToShoot(
        lines: [
          line('a', status: OcptShotStatus.shot),
          line('b', status: OcptShotStatus.retake),
          line('c', status: OcptShotStatus.retake),
        ],
        takesByShotId: const {},
        dayId: 'day-2',
      );

      expect(first?.id, 'b');
    });

    test('prefers a shot to shoot over one to redo whatever their order', () {
      final first = ocptOnSetFirstShotToShoot(
        lines: [
          line('a', status: OcptShotStatus.retake),
          line('b'),
        ],
        takesByShotId: const {},
        dayId: 'day-2',
      );

      expect(first?.id, 'b');
    });

    test('is null when nothing is left to shoot', () {
      expect(
        ocptOnSetFirstShotToShoot(
          lines: [line('a', status: OcptShotStatus.shot)],
          takesByShotId: const {},
          dayId: 'day-2',
        ),
        isNull,
      );
      expect(
        ocptOnSetFirstShotToShoot(lines: const [], takesByShotId: const {}, dayId: 'day-2'),
        isNull,
      );
    });
  });
}
