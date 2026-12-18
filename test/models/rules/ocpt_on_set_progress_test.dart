// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_progress.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// The rank of each day of the tests.
const _ranks = {'day-1': 0, 'day-2': 1, 'day-3': 2};

/// Build the take [number] of a shot, made on [dayId].
OcptTake _take(String shotId, int number, String dayId) => OcptTake(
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

/// Run the tests of the day readings.
void main() {
  OcptShot shot(String id, OcptShotStatus status, {bool needsCheck = false}) =>
      onSetRuleShot(id: id, status: status, needsCheck: needsCheck);

  group('ocptOnSetIsShotThisDay', () {
    test('needs a validated shot', () {
      expect(
        ocptOnSetIsShotThisDay(
          shot: shot('a', OcptShotStatus.toShoot),
          takes: [_take('a', 1, 'day-1')],
          dayId: 'day-1',
          isPlacedOnDay: true,
        ),
        isFalse,
      );
    });

    test('follows the day of the latest take', () {
      final takes = [_take('a', 1, 'day-1'), _take('a', 2, 'day-2')];
      final validated = shot('a', OcptShotStatus.shot);

      expect(
        ocptOnSetIsShotThisDay(shot: validated, takes: takes, dayId: 'day-2', isPlacedOnDay: true),
        isTrue,
      );
      expect(
        ocptOnSetIsShotThisDay(shot: validated, takes: takes, dayId: 'day-1', isPlacedOnDay: true),
        isFalse,
      );
    });

    test('follows the block of a shot with no take', () {
      final validated = shot('a', OcptShotStatus.shot);

      expect(
        ocptOnSetIsShotThisDay(
          shot: validated,
          takes: const [],
          dayId: 'day-1',
          isPlacedOnDay: true,
        ),
        isTrue,
      );
      expect(
        ocptOnSetIsShotThisDay(
          shot: validated,
          takes: const [],
          dayId: 'day-1',
          isPlacedOnDay: false,
        ),
        isFalse,
      );
    });
  });

  group('ocptOnSetIsShotRetakenThisDay', () {
    test('needs takes this day and on an earlier one', () {
      final takes = [_take('a', 1, 'day-1'), _take('a', 2, 'day-2')];

      expect(
        ocptOnSetIsShotRetakenThisDay(takes: takes, dayId: 'day-2', dayRankById: _ranks),
        isTrue,
      );
      expect(
        ocptOnSetIsShotRetakenThisDay(takes: takes, dayId: 'day-1', dayRankById: _ranks),
        isFalse,
      );
      expect(
        ocptOnSetIsShotRetakenThisDay(takes: takes, dayId: 'day-3', dayRankById: _ranks),
        isFalse,
      );
    });

    test('ignores a take of a day that is gone', () {
      final takes = [_take('a', 1, 'gone'), _take('a', 2, 'day-2')];

      expect(
        ocptOnSetIsShotRetakenThisDay(takes: takes, dayId: 'day-2', dayRankById: _ranks),
        isFalse,
      );
    });
  });

  test('ocptOnSetDayProgress counts what the day shot, retook, must redo and complete', () {
    final shots = [
      shot('shot-today', OcptShotStatus.shot),
      shot('shot-before', OcptShotStatus.shot),
      shot('retaken', OcptShotStatus.shot),
      shot('redo', OcptShotStatus.retake),
      shot('added', OcptShotStatus.toShoot, needsCheck: true),
    ];
    final progress = ocptOnSetDayProgress(
      dayShots: shots,
      takesByShotId: {
        'shot-today': [_take('shot-today', 1, 'day-2')],
        'shot-before': [_take('shot-before', 1, 'day-1')],
        'retaken': [_take('retaken', 1, 'day-1'), _take('retaken', 2, 'day-2')],
        'redo': [_take('redo', 1, 'day-1')],
      },
      dayId: 'day-2',
      dayRankById: _ranks,
    );

    expect(progress.plannedCount, 5);
    expect([for (final s in progress.shotThisDay) s.id], ['shot-today', 'retaken']);
    expect(progress.shotCount, 2);
    expect([for (final s in progress.retakenThisDay) s.id], ['retaken']);
    expect([for (final s in progress.toRedo) s.id], ['redo']);
    expect([for (final s in progress.toComplete) s.id], ['added']);
  });
}
