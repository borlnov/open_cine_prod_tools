// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';

/// The number of the first file of a sound recorder that has recorded nothing yet.
const ocptFirstRecorderFileNumber = '0001';

/// The short name the first sound recorder of a project is born with.
const ocptFirstRecorderLabel = 'Son';

/// How many digits the take number of a slate file name is written with at least.
const _ocptSlateTakeWidth = 2;

/// Get the label of the day folder of a recorder for the shooting day on [date]: `YYMMDD`
/// (`261209` for the 9th of December 2026).
String ocptDayFolderLabel(DateTime date) =>
    '${(date.year % 100).toString().padLeft(2, '0')}'
    '${date.month.toString().padLeft(2, '0')}'
    '${date.day.toString().padLeft(2, '0')}';

/// Get the day a folder [label] was opened for: the label without the `-2` a second card of the
/// same day carries.
String ocptDayFolderBase(String label) => label.replaceFirst(RegExp(r'-\d+$'), '');

/// Get the label of the folder that follows [label] on the same day: `261209-2` follows `261209`,
/// and `261209-3` follows `261209-2`. A new folder never resets the file number.
String ocptNextDayFolderLabel(String label) {
  final match = RegExp(r'^(.*)-(\d+)$').firstMatch(label);
  if (match == null) {
    return '$label-2';
  }

  return '${match.group(1)}-${int.parse(match.group(2)!) + 1}';
}

/// Get the name a sound recorder gives the file of a take when it names it after the slate: the
/// shot code and the take number, `2-3-T04`.
///
/// A `/` of [shotCode] cannot appear in a file name, so it is written `-`. A take with no code
/// reads `T04` alone.
String ocptSlateFileNumber({required String shotCode, required int takeNumber}) {
  final take = 'T${takeNumber.toString().padLeft(_ocptSlateTakeWidth, '0')}';
  final code = shotCode.trim().replaceAll('/', '-');

  return code.isEmpty ? take : '$code-$take';
}

/// Get what a recorder naming its files after the slate is proposed for a sound-only take, which
/// has no shot and no slate: the prefix of its [lastNumber] (`2-3-` of `2-3-T04`), whose rest is
/// left to type, or nothing when it has none.
String ocptSoundOnlySlatePrefix(String? lastNumber) {
  final index = lastNumber?.lastIndexOf('-') ?? -1;

  return index < 0 ? '' : lastNumber!.substring(0, index + 1);
}

/// Get the short name a new sound recorder is proposed: `Son`, then `Son 2`, `Son 3`… the first one
/// that none of [usedLabels] has, case apart.
String ocptNextRecorderLabel(Iterable<String> usedLabels) {
  final used = usedLabels.map((label) => label.trim().toLowerCase()).toSet();
  if (!used.contains(ocptFirstRecorderLabel.toLowerCase())) {
    return ocptFirstRecorderLabel;
  }

  var number = 2;
  while (used.contains('${ocptFirstRecorderLabel.toLowerCase()} $number')) {
    number++;
  }

  return '$ocptFirstRecorderLabel $number';
}

/// Get the number a device is proposed for its next file.
///
/// A device that names its files after the slate gets [slateNumber]. One that counts on follows its
/// [lastNumber] (the zeros kept), or starts at [firstNumber] when it has recorded nothing.
String ocptProposedFileNumber({
  required OcptFileNumbering numbering,
  required String? lastNumber,
  required String slateNumber,
  required String firstNumber,
}) {
  if (numbering == OcptFileNumbering.slate) {
    return slateNumber;
  }

  return lastNumber == null ? firstNumber : ocptIncrementTrailingNumber(lastNumber);
}

/// The line a sound recorder is proposed for a take: the day folder it records into and the number
/// of its file. It is born unverified and without an opinion.
class OcptProposedRecorderLine extends Equatable {
  /// The label of the folder the file goes in.
  final String folderLabel;

  /// Whether the folder is the one the recorder's last line was in, so that the line stays in it.
  final bool continuesFolder;

  /// The number proposed for the file.
  final String fileNumber;

  /// Class constructor
  const OcptProposedRecorderLine({
    required this.folderLabel,
    required this.continuesFolder,
    required this.fileNumber,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [folderLabel, continuesFolder, fileNumber];
}

/// Get the line a sound recorder is proposed for a take made on the day whose folder is
/// [dayFolderLabel].
///
/// [lastFolderLabel] and [lastNumber] are those of the recorder's last line, or null when it has
/// none. The recorder stays in its folder while the take is of the day that folder was opened for
/// (a second card of the day, `261209-2`, included); a take of another day opens the folder of
/// that day. The file number never resets with the folder.
OcptProposedRecorderLine ocptProposeRecorderLine({
  required OcptFileNumbering numbering,
  required String dayFolderLabel,
  required String? lastFolderLabel,
  required String? lastNumber,
  required String slateNumber,
}) {
  final continues = lastFolderLabel != null && ocptDayFolderBase(lastFolderLabel) == dayFolderLabel;

  return OcptProposedRecorderLine(
    folderLabel: continues ? lastFolderLabel : dayFolderLabel,
    continuesFolder: continues,
    fileNumber: ocptProposedFileNumber(
      numbering: numbering,
      lastNumber: lastNumber,
      slateNumber: slateNumber,
      firstNumber: ocptFirstRecorderFileNumber,
    ),
  );
}
