// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_context.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_rules.dart';

/// Where the sound-only takes improvised on set go in one order of printing: under a shot, after
/// the last printed shot of a sequence, or in the closing list.
///
/// A working class of the building, built once and dropped with it.
class OcptScriptReportPlacement {
  /// The takes of lines that go under the shot, by the shot's id.
  final Map<String, List<OcptTake>> underShot;

  /// The takes of lines that go after a sequence, by the id of its last printed shot.
  final Map<String, List<OcptTake>> afterSequence;

  /// The takes that go in the closing list.
  final List<OcptTake> closing;

  /// Class constructor
  OcptScriptReportPlacement._({
    required this.underShot,
    required this.afterSequence,
    required this.closing,
  });

  /// Place [takes], in the order they were made, among [printedShots], in the order they print.
  ///
  /// A take of lines goes under the shot it names when that shot is printed; failing that after the
  /// last printed shot of the first sequence it is attached to (or that its shot belongs to) that
  /// has a printed shot; failing that, and for every other nature, in the closing list. Every take
  /// is placed exactly once.
  factory OcptScriptReportPlacement.of({
    required OcptScriptReportContext context,
    required List<OcptTake> takes,
    required List<OcptShot> printedShots,
  }) {
    final printedIds = {for (final shot in printedShots) shot.id};
    final lastShotOfSequence = <String, String>{};
    for (final shot in printedShots) {
      final sequence = context.sequenceByShotId[shot.id];
      if (sequence != null) {
        lastShotOfSequence[sequence.id] = shot.id;
      }
    }

    final underShot = <String, List<OcptTake>>{};
    final afterSequence = <String, List<OcptTake>>{};
    final closing = <OcptTake>[];

    for (final take in takes) {
      final shotId = take.shotId;
      if (!ocptScriptReportIsLines(take)) {
        closing.add(take);
      } else if (shotId != null && printedIds.contains(shotId)) {
        underShot.putIfAbsent(shotId, () => []).add(take);
      } else {
        final sceneIds = [
          ...take.sceneIds,
          if (shotId != null)
            if (context.sequenceByShotId[shotId] case final sequence?) sequence.id,
        ];
        final lastShotId = sceneIds
            .map((sceneId) => lastShotOfSequence[sceneId])
            .nonNulls
            .firstOrNull;
        if (lastShotId == null) {
          closing.add(take);
        } else {
          afterSequence.putIfAbsent(lastShotId, () => []).add(take);
        }
      }
    }

    return OcptScriptReportPlacement._(
      underShot: underShot,
      afterSequence: afterSequence,
      closing: closing,
    );
  }
}
