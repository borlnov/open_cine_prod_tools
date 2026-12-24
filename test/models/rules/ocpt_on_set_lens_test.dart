// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_lens.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// Build a line carrying the lens [lens].
OcptTakeMedia _line(int index, String lens) => OcptTakeMedia(
  id: 'line-$index',
  takeId: 'take-$index',
  deviceId: 'cam-a',
  loadId: null,
  fileNumber: 'C00$index',
  lens: lens,
  elementId: null,
  isVerified: false,
  verdict: OcptTakeVerdict.undecided,
);

/// Build a shot that plans the lens [lens].
OcptShot _shot(String id, String lens) => onSetRuleShot(id: id, lens: lens);

/// Run the tests of the rules about the lenses.
void main() {
  group('ocptLensDiffers', () {
    test('is false when either lens is empty', () {
      expect(ocptLensDiffers('', '35 mm'), isFalse);
      expect(ocptLensDiffers('50 mm', ''), isFalse);
      expect(ocptLensDiffers(' ', '  '), isFalse);
    });

    test('ignores case and spaces', () {
      expect(ocptLensDiffers('35 mm', '35MM'), isFalse);
      expect(ocptLensDiffers('35mm', ' 35 mm '), isFalse);
    });

    test('is true for two different lenses', () {
      expect(ocptLensDiffers('50 mm', '35 mm'), isTrue);
    });
  });

  group('ocptKnownLenses', () {
    test('lists the mounted lenses by decreasing use, then the planned ones', () {
      final known = ocptKnownLenses(
        lines: [
          _line(1, '35 mm'),
          _line(2, '85 mm'),
          _line(3, '85 mm'),
          _line(4, ''),
          _line(5, '85MM'),
        ],
        shots: [_shot('a', '50 mm'), _shot('b', '35mm'), _shot('c', '')],
      );

      expect(known, ['85 mm', '35 mm', '50 mm']);
    });

    test('is empty when nothing is known', () {
      expect(ocptKnownLenses(lines: const [], shots: [_shot('a', '')]), isEmpty);
    });

    test('keeps eight lenses at most', () {
      final known = ocptKnownLenses(
        lines: [for (var index = 0; index < 10; index++) _line(index, '${10 + index} mm')],
        shots: const [],
      );

      expect(known, hasLength(ocptKnownLensesLimit));
    });
  });
}
