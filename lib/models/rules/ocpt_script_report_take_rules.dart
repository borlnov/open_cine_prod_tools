// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_attachment.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_context.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_cell.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_row.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Get the devices of [media] that have a line on one of [takes], cameras then recorders, each
/// kind in the order of the devices: the columns of a table of takes.
List<OcptRecordingDevice> ocptScriptReportColumnsOf(
  OcptOnSetMedia media,
  Iterable<OcptTake> takes,
) {
  final takeIds = {for (final take in takes) take.id};
  final deviceIds = {
    for (final line in media.lines)
      if (takeIds.contains(line.takeId)) line.deviceId,
  };
  final devices = [
    for (final device in media.devices)
      if (deviceIds.contains(device.id)) device,
  ];

  return [
    for (final kind in OcptRecordingDeviceKind.values)
      for (final device in devices)
        if (device.kind == kind) device,
  ];
}

/// Get the useful time of a shot over its [takes] in milliseconds: the length of its first circled
/// take, failing that of its last good one (the verdict of the script supervisor), or null when no
/// take is circled or good, or when the take kept was not timed.
int? ocptScriptReportUsefulMsOf(List<OcptTake> takes) {
  final sorted = [...takes]..sort((a, b) => a.takeNumber.compareTo(b.takeNumber));
  final circled = sorted.where((take) => take.isCircled).firstOrNull;
  final kept = circled ?? sorted.where((take) => take.verdict == OcptTakeVerdict.good).lastOrNull;

  return kept?.durationMs;
}

/// Build the cell of the device [device] on [take]: nothing when it has no line, `no sound` for a
/// recorder on a take shot without sound, its reel, its number, its lens and its opinion otherwise.
OcptScriptReportDeviceCell? ocptScriptReportCellOf({
  required OcptScriptReportContext context,
  required OcptTake take,
  required OcptRecordingDevice device,
}) {
  if (take.isMos && device.kind == OcptRecordingDeviceKind.soundRecorder) {
    return const OcptScriptReportDeviceCell.noSound();
  }

  final line = context.source.media.lineOf(take.id, device.id);

  return line == null ? null : _cellOfLine(context.source.media, line);
}

/// Build the cell of [line].
OcptScriptReportDeviceCell _cellOfLine(OcptOnSetMedia media, OcptTakeMedia line) =>
    OcptScriptReportDeviceCell(
      reel: media.loadOf(line.loadId)?.label ?? "",
      number: line.fileNumber,
      isVerified: line.isVerified,
      lens: line.lens,
      opinion: line.verdict,
    );

/// Build the row of [take] in a table whose devices are [columns].
OcptScriptReportTakeRow ocptScriptReportTakeRowOf({
  required OcptScriptReportContext context,
  required OcptTake take,
  required List<OcptRecordingDevice> columns,
}) => OcptScriptReportTakeRow(
  takeNumber: take.takeNumber,
  dayNumber: context.dayNumberOf(take.shootingDayId),
  recordedAt: take.recordedAt.toLocal(),
  durationMs: take.durationMs,
  verdict: take.verdict,
  isCircled: take.isCircled,
  isMos: take.isMos,
  isNoSoundInNotes:
      take.isMos && !columns.any((device) => device.kind == OcptRecordingDeviceKind.soundRecorder),
  cells: [
    for (final device in columns)
      ocptScriptReportCellOf(context: context, take: take, device: device),
  ],
  tags: context.tagTextsOf(take),
  photoCount: context.photoCountOf(take),
);

/// Tell whether [take], a sound-only take improvised on set, is one of lines, which has a verdict
/// and goes under the shot or the sequence it is attached to.
bool ocptScriptReportIsLines(OcptTake take) => ocptSoundOnlyHasVerdict(take.soundOnlyKind);

/// Build the entry of the improvised sound-only take [take] in the list of sound-only takes.
OcptScriptReportSoundTake ocptScriptReportSoundTakeOf({
  required OcptScriptReportContext context,
  required OcptTake take,
}) {
  final media = context.source.media;
  final lines = media.linesOf(take.id);
  final shot = take.shotId == null ? null : context.shotOf(take.shotId!);
  final places = context.source.places;

  return OcptScriptReportSoundTake(
    title: ocptImprovisedSoundOnlyLabel(
      dayTag: context.wording.dayTagOf(context.dayNumberOf(take.shootingDayId)),
      soundOnlyWord: context.wording.soundOnlyWord,
      takeNumber: take.takeNumber,
    ),
    takeId: take.id,
    kind: take.soundOnlyKind ?? OcptSoundOnlyKind.wildLines,
    label: take.label,
    attachment: OcptScriptReportAttachment(
      sceneNumbers: [
        for (final sceneId in take.sceneIds)
          if (context.source.plan.sceneNumberBySceneId[sceneId] case final number?) number,
      ],
      shotCode: shot == null ? null : context.codeOf(shot),
      locationName: places.locationNameOf(take.locationId),
      setName: places.setNameOf(take.setId),
    ),
    files: [
      for (final line in lines)
        [
          media.loadOf(line.loadId)?.label ?? "",
          line.fileNumber,
        ].where((part) => part.isNotEmpty).join(" "),
    ],
    durationMs: take.durationMs,
    verdict: take.verdict,
    recorderOpinion: _opinionOf(lines),
    isCircled: take.isCircled,
    tags: context.tagTextsOf(take),
    photoCount: context.photoCountOf(take),
    dayNumber: context.dayNumberOf(take.shootingDayId),
    recordedAt: take.recordedAt.toLocal(),
  );
}

/// Put the opinions of [lines] together: no good when one of them says so, otherwise good when one
/// does, otherwise undecided.
OcptTakeVerdict _opinionOf(List<OcptTakeMedia> lines) {
  if (lines.any((line) => line.verdict == OcptTakeVerdict.noGood)) {
    return OcptTakeVerdict.noGood;
  }

  return lines.any((line) => line.verdict == OcptTakeVerdict.good)
      ? OcptTakeVerdict.good
      : OcptTakeVerdict.undecided;
}
