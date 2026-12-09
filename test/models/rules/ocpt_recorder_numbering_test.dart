// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';

/// Run the tests of the rules that number the files of a sound recorder.
void main() {
  group('day folders', () {
    test('writes the day as YYMMDD', () {
      expect(ocptDayFolderLabel(DateTime(2026, 12, 9)), '261209');
      expect(ocptDayFolderLabel(DateTime(2027, 1, 3)), '270103');
    });

    test('names a second and a third card of the day', () {
      expect(ocptNextDayFolderLabel('261209'), '261209-2');
      expect(ocptNextDayFolderLabel('261209-2'), '261209-3');
      expect(ocptDayFolderBase('261209-3'), '261209');
      expect(ocptDayFolderBase('261209'), '261209');
    });
  });

  group('names', () {
    test('composes the slate file name', () {
      expect(ocptSlateFileNumber(shotCode: '2/3', takeNumber: 4), '2-3-T04');
      expect(ocptSlateFileNumber(shotCode: '', takeNumber: 12), 'T12');
    });

    test('proposes the first free recorder label', () {
      expect(ocptNextRecorderLabel(const []), 'Son');
      expect(ocptNextRecorderLabel(const ['Son']), 'Son 2');
      expect(ocptNextRecorderLabel(const ['son', 'Son 2']), 'Son 3');
    });
  });

  group('ocptProposeRecorderLine', () {
    test('starts at 0001 in the folder of the day', () {
      final line = ocptProposeRecorderLine(
        numbering: OcptFileNumbering.sequential,
        dayFolderLabel: '261209',
        lastFolderLabel: null,
        lastNumber: null,
        slateNumber: '2-3-T01',
      );

      expect(line.fileNumber, '0001');
      expect(line.folderLabel, '261209');
      expect(line.continuesFolder, isFalse);
    });

    test('follows the number and stays in a second card of the same day', () {
      final line = ocptProposeRecorderLine(
        numbering: OcptFileNumbering.sequential,
        dayFolderLabel: '261209',
        lastFolderLabel: '261209-2',
        lastNumber: '0009',
        slateNumber: '',
      );

      expect(line.fileNumber, '0010');
      expect(line.folderLabel, '261209-2');
      expect(line.continuesFolder, isTrue);
    });

    test('opens the folder of a new day without resetting the number', () {
      final line = ocptProposeRecorderLine(
        numbering: OcptFileNumbering.sequential,
        dayFolderLabel: '261210',
        lastFolderLabel: '261209',
        lastNumber: '0042',
        slateNumber: '',
      );

      expect(line.fileNumber, '0043');
      expect(line.folderLabel, '261210');
      expect(line.continuesFolder, isFalse);
    });

    test('composes the slate number when the recorder names its files so', () {
      final line = ocptProposeRecorderLine(
        numbering: OcptFileNumbering.slate,
        dayFolderLabel: '261209',
        lastFolderLabel: '261209',
        lastNumber: '0042',
        slateNumber: '2-3-T04',
      );

      expect(line.fileNumber, '2-3-T04');
    });
  });
}
