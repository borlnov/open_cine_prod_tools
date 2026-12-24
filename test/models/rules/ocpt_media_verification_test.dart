// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_verification.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Build the line of [device] on [take], with the given reel and verification.
OcptTakeMedia _line(String take, String device, {String load = 'l1', bool verified = false}) =>
    OcptTakeMedia(
      id: '$take/$device',
      takeId: take,
      deviceId: device,
      loadId: load,
      fileNumber: 'C001',
      lens: '',
      elementId: null,
      isVerified: verified,
      verdict: OcptTakeVerdict.undecided,
    );

/// Run the tests of the verification and shift rules.
void main() {
  DateTime at(String id) => DateTime.utc(2026, 1, 1, int.parse(id.substring(1)));

  group('ocptLinesVerifiedWith', () {
    test('takes the earlier unverified lines of the same device and reel, not the others', () {
      final lines = [
        _line('t1', 'a'),
        _line('t2', 'a', verified: true),
        _line('t3', 'a'),
        _line('t1', 'b'),
        _line('t1', 'a', load: 'l2'),
        _line('t4', 'a'),
      ];

      final carried = ocptLinesVerifiedWith(line: lines[2], lines: lines, recordedAtOf: at);

      expect(carried.map((line) => line.id), ['t1/a']);
    });

    test('takes the earlier lines of every reel when the numbers run on across reels', () {
      final lines = [
        _line('t1', 'a'),
        _line('t2', 'a', load: 'l2'),
        _line('t3', 'a', load: 'l2'),
        _line('t1', 'b'),
      ];

      final carried = ocptLinesVerifiedWith(
        line: lines[2],
        lines: lines,
        recordedAtOf: at,
        acrossReels: true,
      );

      expect(carried.map((line) => line.takeId), unorderedEquals(['t1', 't2']));
    });
  });

  group('ocptLaterLinesInSequence', () {
    test('lists the later lines of the device and reel in take order', () {
      final lines = [_line('t3', 'a'), _line('t1', 'a'), _line('t2', 'a'), _line('t2', 'b')];

      final later = ocptLaterLinesInSequence(line: lines[1], lines: lines, recordedAtOf: at);

      expect(later.map((line) => line.takeId), ['t2', 't3']);
    });

    test('stops at the reel, unless the numbers run on across reels', () {
      final lines = [_line('t1', 'a'), _line('t2', 'a'), _line('t3', 'a', load: 'l2')];

      expect(
        ocptLaterLinesInSequence(
          line: lines[0],
          lines: lines,
          recordedAtOf: at,
        ).map((line) => line.takeId),
        ['t2'],
      );
      expect(
        ocptLaterLinesInSequence(
          line: lines[0],
          lines: lines,
          recordedAtOf: at,
          acrossReels: true,
        ).map((line) => line.takeId),
        ['t2', 't3'],
      );
    });
  });

  group('ocptCorrectionOffset', () {
    test('is null when nothing moved or no number can be read', () {
      expect(ocptCorrectionOffset(original: 'C001', corrected: 'C001'), isNull);
      expect(ocptCorrectionOffset(original: 'C001', corrected: 'zz'), isNull);
      expect(ocptCorrectionOffset(original: 'C001', corrected: 'C004'), 3);
    });
  });
}
