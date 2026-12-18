// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';

/// Get the lines that verifying [line] verifies with it: every earlier line of the same device, on
/// the same reel, that is not verified yet. A device whose numbers run on across its reels (a sound
/// recorder, whose file number never resets with its day folder) has [acrossReels] set, and its
/// earlier lines of every reel are verified with it.
///
/// "Earlier" is by the time of the take ([recordedAtOf]), the line itself excluded. Verifying the
/// number of the latest take says the whole sequence before it is consistent, so the sequence is
/// closed in one gesture. Un-verifying a line closes nothing: it touches that line alone.
List<OcptTakeMedia> ocptLinesVerifiedWith({
  required OcptTakeMedia line,
  required Iterable<OcptTakeMedia> lines,
  required DateTime Function(String takeId) recordedAtOf,
  bool acrossReels = false,
}) => [
  for (final other in lines)
    if (other.id != line.id &&
        other.deviceId == line.deviceId &&
        (acrossReels || other.loadId == line.loadId) &&
        !other.isVerified &&
        ocptTakeComesBefore(other.takeId, line.takeId, recordedAtOf))
      other,
];

/// Get the lines recorded after [line] by the same device on the same reel, verified or not, in the
/// order of their takes: the ones a corrected number may carry along. With [acrossReels], the later
/// lines of every reel of the device are, as for [ocptLinesVerifiedWith].
List<OcptTakeMedia> ocptLaterLinesInSequence({
  required OcptTakeMedia line,
  required Iterable<OcptTakeMedia> lines,
  required DateTime Function(String takeId) recordedAtOf,
  bool acrossReels = false,
}) {
  final later = [
    for (final other in lines)
      if (other.id != line.id &&
          other.deviceId == line.deviceId &&
          (acrossReels || other.loadId == line.loadId) &&
          ocptTakeComesBefore(line.takeId, other.takeId, recordedAtOf))
        other,
  ]..sort((a, b) => ocptTakeComesBefore(a.takeId, b.takeId, recordedAtOf) ? -1 : 1);

  return later;
}

/// Get how far the correction of a number carried it, as the shift to offer the later lines, or
/// null when there is nothing to offer: either number ends with no digit, or the correction left
/// the number where it was.
int? ocptCorrectionOffset({required String original, required String corrected}) {
  final offset = ocptTrailingNumberOffset(from: original, to: corrected);

  return offset == null || offset == 0 ? null : offset;
}
