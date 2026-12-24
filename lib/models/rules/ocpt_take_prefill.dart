// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';

/// The number of the first file of a camera on a reel: the clip counter restarts there.
const ocptFirstClipNumber = 'C001';

/// How many digits the counter of a reel and the one of a clip are written with at least.
const _ocptCounterWidth = 3;

/// The line a device is proposed for a new take, before anybody confirmed it: the reel, the lens
/// and the camera body of its previous line, the number that follows. It is born unverified and
/// without a verdict.
class OcptProposedMediaLine extends Equatable {
  /// The id of the device the line is proposed for.
  final String deviceId;

  /// The id of the reel the device is on, or null when its previous line named none.
  final String? loadId;

  /// The number proposed for the file.
  final String fileNumber;

  /// The lens of the previous line, carried on.
  final String lens;

  /// The id of the camera body of the previous line, carried on.
  final String? elementId;

  /// Class constructor
  const OcptProposedMediaLine({
    required this.deviceId,
    required this.loadId,
    required this.fileNumber,
    required this.lens,
    required this.elementId,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [deviceId, loadId, fileNumber, lens, elementId];
}

/// Get the lines a new take is born with: one per device that had a line on the previous take.
///
/// [lines] are the live lines of every take of the project, in the order the devices are shown,
/// and [recordedAtOf] tells when a take was recorded. The previous take is the one recorded last,
/// all shots together: the numbers follow the device, not the shot. The source of a line is the
/// last line of its device, still by the time of the take, whichever shot it was on. A device that
/// numbers **sequentially** is proposed the number that follows (`C012` gives `C013`, the zeros
/// kept); one that names its files after the slate is proposed [slateNumber], the shot and the
/// take. The reel, the lens and the camera body are carried on either way.
///
/// [numberingOf] gives how each device numbers, by id; a device it does not know is sequential.
/// Nothing is proposed while no take has any line: the first take of a project is for the caller
/// to start from the first camera.
List<OcptProposedMediaLine> ocptProposeMediaLines({
  required List<OcptTakeMedia> lines,
  required DateTime Function(String takeId) recordedAtOf,
  required Map<String, OcptFileNumbering> numberingOf,
  String slateNumber = '',
}) {
  if (lines.isEmpty) {
    return const [];
  }

  final previousTakeId = lines
      .map((line) => line.takeId)
      .reduce((a, b) => ocptTakeComesBefore(a, b, recordedAtOf) ? b : a);
  final proposed = <OcptProposedMediaLine>[];
  for (final onPrevious in lines.where((line) => line.takeId == previousTakeId)) {
    final source = lines
        .where((line) => line.deviceId == onPrevious.deviceId)
        .reduce((a, b) => ocptTakeComesBefore(a.takeId, b.takeId, recordedAtOf) ? b : a);
    final numbering = numberingOf[source.deviceId] ?? OcptFileNumbering.sequential;
    proposed.add(
      OcptProposedMediaLine(
        deviceId: source.deviceId,
        loadId: source.loadId,
        fileNumber: ocptProposedFileNumber(
          numbering: numbering,
          lastNumber: source.fileNumber,
          slateNumber: slateNumber,
          firstNumber: ocptFirstClipNumber,
        ),
        lens: source.lens,
        elementId: source.elementId,
      ),
    );
  }

  return proposed;
}

/// Tell whether the take [a] was recorded before the take [b]: by the time of the take, and by its
/// id when two takes carry the same time, so that every replica orders them alike.
bool ocptTakeComesBefore(String a, String b, DateTime Function(String takeId) recordedAtOf) {
  final byTime = recordedAtOf(a).compareTo(recordedAtOf(b));

  return byTime != 0 ? byTime < 0 : a.compareTo(b) < 0;
}

/// Get the label of the first reel of a device called [deviceLabel]: `A001` for the camera A.
String ocptFirstReelLabel(String deviceLabel) =>
    '$deviceLabel${'1'.padLeft(_ocptCounterWidth, '0')}';

/// Get the label of the reel that follows [reelLabel] on the same device: `A004` follows `A003`.
/// A label that ends with no number is given a counter.
String ocptNextReelLabel(String reelLabel) => ocptTrailingNumberOf(reelLabel) == null
    ? ocptFirstReelLabel(reelLabel)
    : ocptIncrementTrailingNumber(reelLabel);

/// Get the number of the first file of a new reel for a device whose current file is
/// [currentNumber]: the counter restarts at 1, in front of the same letters and as wide as it was
/// (`C012` gives `C001`). With no number to follow, it is [ocptFirstClipNumber].
String ocptRestartedFileNumber(String currentNumber) {
  final match = RegExp(r'^(.*?)(\d+)$', dotAll: true).firstMatch(currentNumber);
  if (match == null) {
    return ocptFirstClipNumber;
  }

  final width = match.group(2)!.length < _ocptCounterWidth
      ? _ocptCounterWidth
      : match.group(2)!.length;

  return '${match.group(1)}${'1'.padLeft(width, '0')}';
}

/// Get the short name a new camera is proposed: the first letter from A that no camera of
/// [usedLabels] has, case apart, then the numbers from 27 on when the alphabet is used up.
String ocptNextDeviceLabel(Iterable<String> usedLabels) {
  final used = usedLabels.map((label) => label.trim().toUpperCase()).toSet();
  for (var code = 'A'.codeUnitAt(0); code <= 'Z'.codeUnitAt(0); code++) {
    final letter = String.fromCharCode(code);
    if (!used.contains(letter)) {
      return letter;
    }
  }

  var number = 27;
  while (used.contains('$number')) {
    number++;
  }

  return '$number';
}
