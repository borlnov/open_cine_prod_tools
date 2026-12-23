// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_progress.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_context.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_day_data.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_placement.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_script_order.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_summary_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_wording.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';

/// The topics of the continuity notes the report prints: dialogue, axis and eyelines, and what the
/// editor must know. The others are the business of the crew.
const _ocptScriptReportTopics = {
  OcptOnSetTopic.dialogue,
  OcptOnSetTopic.axis,
  OcptOnSetTopic.editing,
};

/// Build the script supervisor's report of the days [dayIds] from [source], in shooting order
/// ([isShootingOrder]), in script order ([isScriptOrder]), or both.
///
/// The days are printed in the order of the schedule whatever the order of [dayIds], and an id that
/// names no live day is left out. Every take of a printed day is printed: nothing filters on the
/// verdict or the ring, and each appears once per order printed.
OcptScriptReport ocptBuildScriptReport({
  required OcptScriptReportSource source,
  required OcptScriptReportWording wording,
  required List<String> dayIds,
  required bool isShootingOrder,
  required bool isScriptOrder,
}) {
  final context = OcptScriptReportContext.of(source: source, wording: wording);
  final days = [
    for (final day in source.plan.schedule.days)
      if (dayIds.contains(day.id)) OcptScriptReportDayData.of(context, day),
  ];

  return OcptScriptReport(
    days: [for (final data in days) _dayOf(context, data, isShootingOrder: isShootingOrder)],
    isShootingOrder: isShootingOrder,
    scriptOrder: isScriptOrder && days.isNotEmpty
        ? _scriptOrderOf(context, days, hasClosingList: !isShootingOrder)
        : null,
  );
}

/// Build the printed day [data]: its header, its summary and, when [isShootingOrder], its shots.
OcptScriptReportDay _dayOf(
  OcptScriptReportContext context,
  OcptScriptReportDayData data, {
  required bool isShootingOrder,
}) {
  final day = data.day;
  final columns = ocptScriptReportColumnsOf(context.source.media, [
    for (final takes in data.takesByShotId.values) ...takes,
  ]);
  final summary = ocptScriptReportSummaryOf(context: context, data: data);
  if (!isShootingOrder) {
    return OcptScriptReportDay(
      dayId: day.id,
      dayNumber: day.dayNumber,
      date: day.date,
      summary: summary,
      hasTakes: data.allTakes.isNotEmpty,
      columns: columns,
      shots: const [],
      closingTakes: const [],
    );
  }

  final shots = [
    for (final shot in data.dayShots)
      if (data.takesOf(shot.id).isNotEmpty) shot,
  ]..sort((a, b) => ocptScriptReportTakeOrder(data.takesOf(a.id).first, data.takesOf(b.id).first));
  final placement = OcptScriptReportPlacement.of(
    context: context,
    takes: data.improvised,
    printedShots: shots,
  );

  return OcptScriptReportDay(
    dayId: day.id,
    dayNumber: day.dayNumber,
    date: day.date,
    summary: summary,
    hasTakes: data.allTakes.isNotEmpty,
    columns: columns,
    shots: _shotsOf(
      context,
      shots: shots,
      takesOf: data.takesOf,
      columns: columns,
      placement: placement,
      dayIdsOf: (_) => [day.id],
      isRetaken: (shot) => ocptOnSetIsShotRetakenThisDay(
        takes: context.source.takesByShotId[shot.id] ?? const [],
        dayId: day.id,
        dayRankById: context.dayRankById,
      ),
    ),
    closingTakes: _soundTakesOf(context, placement.closing),
  );
}

/// Build the script-order part over the printed [days]: every shot once, with its takes of all the
/// printed days, in the order of the script.
OcptScriptReportScriptOrder _scriptOrderOf(
  OcptScriptReportContext context,
  List<OcptScriptReportDayData> days, {
  required bool hasClosingList,
}) {
  final takesByShotId = <String, List<OcptTake>>{};
  for (final data in days) {
    for (final entry in data.takesByShotId.entries) {
      takesByShotId.putIfAbsent(entry.key, () => []).addAll(entry.value);
    }
  }
  for (final takes in takesByShotId.values) {
    takes.sort((a, b) => a.takeNumber.compareTo(b.takeNumber));
  }

  final improvised = [for (final data in days) ...data.improvised];
  final printed = [
    for (final sequence in context.sequences)
      for (final shot in sequence.shots)
        if (takesByShotId.containsKey(shot.id)) shot,
  ];
  final columns = ocptScriptReportColumnsOf(context.source.media, [
    for (final takes in takesByShotId.values) ...takes,
  ]);
  final placement = OcptScriptReportPlacement.of(
    context: context,
    takes: improvised,
    printedShots: printed,
  );
  final dayIdsByShotId = {
    for (final entry in takesByShotId.entries)
      entry.key: {for (final take in entry.value) take.shootingDayId}.toList(),
  };
  final shots = {
    for (final shot in _shotsOf(
      context,
      shots: printed,
      takesOf: (shotId) => takesByShotId[shotId] ?? const [],
      columns: columns,
      placement: placement,
      dayIdsOf: (shot) => dayIdsByShotId[shot.id] ?? const [],
      isRetaken: (shot) => (dayIdsByShotId[shot.id] ?? const []).length > 1,
      firstDayId: {
        for (final entry in dayIdsByShotId.entries) entry.key: _firstDayOf(context, entry.value),
      },
    ))
      shot.shotId: shot,
  };

  final sequences = <OcptScriptReportSequence>[];
  for (final sequence in context.sequences) {
    final inSequence = [
      for (final shot in sequence.shots)
        if (shots[shot.id] != null) shots[shot.id]!,
    ];
    if (inSequence.isNotEmpty) {
      sequences.add(
        OcptScriptReportSequence(
          number: context.sceneNumberOf(sequence),
          heading: context.sceneHeadingOf(sequence, sequence.shots.first),
          shots: inSequence,
        ),
      );
    }
  }

  return OcptScriptReportScriptOrder(
    columns: columns,
    hasDayColumn: days.length > 1,
    sequences: sequences,
    closingTakes: hasClosingList ? _soundTakesOf(context, placement.closing) : const [],
  );
}

/// Get the id of the earliest of the days [dayIds] in the schedule.
String _firstDayOf(OcptScriptReportContext context, List<String> dayIds) => ([
  ...dayIds,
]..sort((a, b) => (context.dayRankById[a] ?? 0).compareTo(context.dayRankById[b] ?? 0))).first;

/// Build the printed entries of [shots], in the order given, each over the takes [takesOf] gives.
///
/// [dayIdsOf] names the days the entry reads, which the set it is shot at is looked up on, and
/// [firstDayId] overrides the day that lookup starts from.
List<OcptScriptReportShot> _shotsOf(
  OcptScriptReportContext context, {
  required List<OcptShot> shots,
  required List<OcptTake> Function(String shotId) takesOf,
  required List<OcptRecordingDevice> columns,
  required OcptScriptReportPlacement placement,
  required List<String> Function(OcptShot shot) dayIdsOf,
  required bool Function(OcptShot shot) isRetaken,
  Map<String, String> firstDayId = const {},
}) {
  final lastOfSequence = {
    for (final shot in shots)
      if (context.sequenceByShotId[shot.id] case final sequence?) sequence.id: shot.id,
  };
  final result = <OcptScriptReportShot>[];

  for (final shot in shots) {
    final takes = takesOf(shot.id);
    final sequence = context.sequenceByShotId[shot.id];
    final isLastOfSequence = sequence != null && lastOfSequence[sequence.id] == shot.id;

    result.add(
      OcptScriptReportShot(
        shotId: shot.id,
        code: context.codeOf(shot),
        shotSize: shot.isSoundOnly ? "" : shot.shotSize,
        soundOnlyKind: shot.soundOnlyKind,
        description: shot.framing,
        sceneNumber: context.sceneNumberOf(sequence),
        sceneHeading: context.sceneHeadingOf(sequence, shot),
        setName: _setNameOf(context, shot, firstDayId[shot.id] ?? dayIdsOf(shot).firstOrNull),
        plannedLens: shot.lens,
        isMos: shot.isMos,
        isAddedOnSet: shot.needsCheck && shot.checkReason == OcptShotCheckReason.addedOnSet,
        status: shot.status,
        isRetaken: isRetaken(shot),
        usefulMs: ocptScriptReportUsefulMsOf(takes),
        takes: [
          for (final take in takes)
            ocptScriptReportTakeRowOf(context: context, take: take, columns: columns),
        ],
        soundTakes: _soundTakesOf(context, placement.underShot[shot.id] ?? const []),
        notes: _notesOf(context, shot.id, isOfSequence: false),
        sequenceSoundTakes: isLastOfSequence
            ? _soundTakesOf(context, placement.afterSequence[shot.id] ?? const [])
            : const [],
        sequenceNotes: isLastOfSequence
            ? _notesOf(context, sequence.id, isOfSequence: true)
            : const [],
      ),
    );
  }

  return result;
}

/// Build the entries of the improvised sound-only [takes].
List<OcptScriptReportSoundTake> _soundTakesOf(
  OcptScriptReportContext context,
  List<OcptTake> takes,
) => [for (final take in takes) ocptScriptReportSoundTakeOf(context: context, take: take)];

/// Get the set the schedule shoots [shot] at on the day [dayId], or null.
String? _setNameOf(OcptScriptReportContext context, OcptShot shot, String? dayId) {
  if (dayId == null) {
    return null;
  }

  final setId = ocptOnSetSlotOfShot(context.source.plan, dayId, shot.id)?.setId;

  return context.source.places.setNameOf(setId);
}

/// Build the notes the report prints about [targetId], a shot or (when [isOfSequence]) a sequence:
/// those of the topics the editor reads, in the order they were written.
List<OcptScriptReportNote> _notesOf(
  OcptScriptReportContext context,
  String targetId, {
  required bool isOfSequence,
}) => [
  for (final note in context.source.notes)
    if (_ocptScriptReportTopics.contains(note.topic) &&
        (isOfSequence ? note.shotId == null && note.sceneId == targetId : note.shotId == targetId))
      _noteOf(context, note, isOfSequence: isOfSequence),
];

/// Build the entry of [note].
OcptScriptReportNote _noteOf(
  OcptScriptReportContext context,
  OcptOnSetNote note, {
  required bool isOfSequence,
}) => OcptScriptReportNote(
  topic: note.topic,
  body: note.body,
  characterName: context.source.media.wearerNameOf(note.roleId),
  isOfSequence: isOfSequence,
);
