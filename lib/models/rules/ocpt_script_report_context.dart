// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_wording.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_code.dart';

/// What every step of the building of a report reads: the source, the words, and the joins that
/// would otherwise be walked again for each take.
///
/// A working class of the building, built once and dropped with it.
class OcptScriptReportContext {
  /// What the report is built from.
  final OcptScriptReportSource source;

  /// The words the report is built with.
  final OcptScriptReportWording wording;

  /// The rank of each day in the schedule, by the day's id.
  final Map<String, int> dayRankById;

  /// The sequences of every episode's shot list, in the order of the script: the episodes in their
  /// order, then each shot list's sequences.
  final List<OcptShotSequence> sequences;

  /// The sequence each shot belongs to, by the shot's id.
  final Map<String, OcptShotSequence> sequenceByShotId;

  /// The words of the tags of each take, by the take's id, in the order they sit on it.
  final Map<String, List<String>> tagTextsByTakeId;

  /// How many photos name each take, by the take's id.
  final Map<String, int> photoCountByTakeId;

  /// Class constructor
  OcptScriptReportContext._({
    required this.source,
    required this.wording,
    required this.dayRankById,
    required this.sequences,
    required this.sequenceByShotId,
    required this.tagTextsByTakeId,
    required this.photoCountByTakeId,
  });

  /// Build the context of a report over [source], worded by [wording].
  factory OcptScriptReportContext.of({
    required OcptScriptReportSource source,
    required OcptScriptReportWording wording,
  }) {
    final plan = source.plan;
    final sequences = [for (final shotList in plan.shotLists) ...shotList.sequences];
    final tagTexts = <String, List<String>>{};
    for (final tag in source.tags) {
      final text = wording.tagTextById[tag.id] ?? "";
      if (text.isNotEmpty) {
        tagTexts.putIfAbsent(tag.takeId, () => []).add(text);
      }
    }
    final photoCounts = <String, int>{};
    for (final photo in source.photos) {
      final takeId = photo.takeId;
      if (takeId != null) {
        photoCounts[takeId] = (photoCounts[takeId] ?? 0) + 1;
      }
    }

    return OcptScriptReportContext._(
      source: source,
      wording: wording,
      dayRankById: {for (final (index, day) in plan.schedule.days.indexed) day.id: index},
      sequences: sequences,
      sequenceByShotId: {
        for (final sequence in sequences)
          for (final shot in sequence.shots) shot.id: sequence,
      },
      tagTextsByTakeId: tagTexts,
      photoCountByTakeId: photoCounts,
    );
  }

  /// Get the shot [shotId], or null when it is gone.
  OcptShot? shotOf(String shotId) => source.plan.shotsById[shotId];

  /// Get the code of [shot] as the screen words it.
  String codeOf(OcptShot shot) => ocptShotCodeLabel(shot, soundOnlyWord: wording.soundOnlyWord);

  /// Get the number of the shooting day [dayId], or zero when it is gone.
  int dayNumberOf(String dayId) => source.plan.schedule.daysById[dayId]?.dayNumber ?? 0;

  /// Get the number of the sequence [sequence], or an empty text for the orphan group.
  String sceneNumberOf(OcptShotSequence? sequence) => switch (sequence) {
    OcptSceneShotSequence() => sequence.displaySceneNumber,
    _ => "",
  };

  /// Get the heading of the sequence [sequence], or the heading the orphan [shot] kept.
  String sceneHeadingOf(OcptShotSequence? sequence, OcptShot shot) => switch (sequence) {
    OcptSceneShotSequence() => sequence.heading,
    _ => shot.orphanedHeading ?? "",
  };

  /// Get the words of the tags of [take].
  List<String> tagTextsOf(OcptTake take) => tagTextsByTakeId[take.id] ?? const [];

  /// Get how many photos name [take].
  int photoCountOf(OcptTake take) => photoCountByTakeId[take.id] ?? 0;
}
