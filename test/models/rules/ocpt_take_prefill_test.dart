// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Build the line of [device] on [take], with the given reel and verification.
OcptTakeMedia _line(String take, String device, String number, {String? load = 'load-1'}) =>
    OcptTakeMedia(
      id: '$take/$device',
      takeId: take,
      deviceId: device,
      loadId: load,
      fileNumber: number,
      lens: '35 mm',
      elementId: 'body-1',
      isVerified: false,
      verdict: OcptTakeVerdict.undecided,
    );

/// Run the tests of the prefill rules of a new take.
void main() {
  final times = {
    't1': DateTime.utc(2026, 1, 1, 9),
    't2': DateTime.utc(2026, 1, 1, 10),
    't3': DateTime.utc(2026, 1, 1, 11),
  };
  DateTime at(String id) => times[id]!;

  group('ocptProposeMediaLines', () {
    test('proposes nothing while no take has any line', () {
      expect(
        ocptProposeMediaLines(lines: const [], recordedAtOf: at, numberingOf: const {}),
        isEmpty,
      );
    });

    test('increments each device from its last line and carries the reel and the lens', () {
      final proposed = ocptProposeMediaLines(
        lines: [_line('t1', 'a', 'C001'), _line('t2', 'a', 'C002'), _line('t2', 'b', 'D010')],
        recordedAtOf: at,
        numberingOf: const {},
      );

      expect(proposed.map((line) => '${line.deviceId}:${line.fileNumber}'), ['a:C003', 'b:D011']);
      expect(proposed.first.loadId, 'load-1');
      expect(proposed.first.lens, '35 mm');
      expect(proposed.first.elementId, 'body-1');
    });

    test('follows the device across shots: the source is its latest line', () {
      final proposed = ocptProposeMediaLines(
        lines: [_line('t3', 'a', 'C007'), _line('t1', 'a', 'C001')],
        recordedAtOf: at,
        numberingOf: const {},
      );

      expect(proposed.single.fileNumber, 'C008');
    });

    test('composes the number of a device that names its files after the slate', () {
      final proposed = ocptProposeMediaLines(
        lines: [_line('t1', 'a', 'S12')],
        recordedAtOf: at,
        numberingOf: const {'a': OcptFileNumbering.slate},
        slateNumber: '2-3-T04',
      );

      expect(proposed.single.fileNumber, '2-3-T04');
    });
  });

  group('reel and camera names', () {
    test('names the first and the next reel', () {
      expect(ocptFirstReelLabel('A'), 'A001');
      expect(ocptNextReelLabel('A003'), 'A004');
    });

    test('restarts a file number at the first clip, as wide as it was', () {
      expect(ocptRestartedFileNumber('C012'), 'C001');
      expect(ocptRestartedFileNumber('x'), ocptFirstClipNumber);
    });

    test('proposes the first free letter, then numbers', () {
      expect(ocptNextDeviceLabel(const []), 'A');
      expect(ocptNextDeviceLabel(const ['A', 'b']), 'C');
      expect(ocptNextDeviceLabel([for (var c = 65; c <= 90; c++) String.fromCharCode(c)]), '27');
    });
  });
}
