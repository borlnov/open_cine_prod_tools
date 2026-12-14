// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_progress.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_context.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_day_data.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_reels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_reel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_summary.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_script_report_reel_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';

/// Build the summary of the day [data] holds.
OcptScriptReportSummary ocptScriptReportSummaryOf({
  required OcptScriptReportContext context,
  required OcptScriptReportDayData data,
}) {
  final source = context.source;
  final progress = ocptOnSetDayProgress(
    dayShots: data.dayShots,
    takesByShotId: source.takesByShotId,
    dayId: data.day.id,
    dayRankById: context.dayRankById,
  );
  final takesToday = data.takesByShotId.values.expand((takes) => takes).toList();
  final pictureTakes = takesToday.where((take) => take.kind == OcptTakeKind.picture).toList();
  final shotsWithTakes = [
    for (final shot in data.dayShots)
      if (data.takesOf(shot.id).isNotEmpty) shot,
  ];
  final estimates = [
    for (final shot in shotsWithTakes)
      if (shot.estimatedDurationMs != null) shot.estimatedDurationMs!,
  ];
  final reels = _reelsOf(source.media, data.allTakes);

  return OcptScriptReportSummary(
    firstTake: data.allTakes.firstOrNull?.recordedAt.toLocal(),
    lastTake: data.allTakes.lastOrNull?.recordedAt.toLocal(),
    shotsShot: progress.shotCount,
    shotsRetaken: progress.retakenThisDay.length,
    shotsToRedo: progress.toRedo.length,
    shotsStarted: shotsWithTakes.where((shot) => shot.status == OcptShotStatus.toShoot).length,
    plannedNotShot: [
      for (final shot in data.placedShots)
        if (data.takesOf(shot.id).isEmpty && shot.status != OcptShotStatus.shot)
          context.codeOf(shot),
    ],
    sequencesFinished: _sequencesOf(context, data, isFinished: true),
    sequencesStarted: _sequencesOf(context, data, isFinished: false),
    usefulMs: [
      for (final shot in shotsWithTakes) ocptScriptReportUsefulMsOf(data.takesOf(shot.id)) ?? 0,
    ].fold(0, (sum, value) => sum + value),
    plannedMs: estimates.isEmpty ? null : estimates.fold<int>(0, (sum, value) => sum + value),
    takeCount: pictureTakes.length,
    falseStartCount: _countTagged(context, pictureTakes, ocptFalseStartPhraseKey),
    incompleteCount: _countTagged(context, pictureTakes, ocptIncompletePhraseKey),
    soundOnlyCount: [
      ...takesToday.where((take) => take.kind == OcptTakeKind.soundOnly),
      ...data.improvised,
    ].length,
    addedOnSetCount: data.dayShots
        .where((shot) => shot.needsCheck && shot.checkReason == OcptShotCheckReason.addedOnSet)
        .length,
    tracksMediaOffload: source.media.tracksMediaOffload,
    reels: reels,
    reelsToOffloadCount: source.media.tracksMediaOffload
        ? {
            for (final device in reels)
              for (final reel in device.reels)
                if (reel.state == OcptScriptReportReelState.inDevice ||
                    reel.state == OcptScriptReportReelState.toOffload)
                  "${device.deviceLabel}/${reel.label}",
          }.length
        : 0,
    unverifiedCount: [
      for (final take in data.allTakes)
        ...source.media.linesOf(take.id).where((line) => !line.isVerified),
    ].length,
  );
}

/// Count the [takes] that carry the seeded tag [phraseKey].
int _countTagged(OcptScriptReportContext context, List<OcptTake> takes, String phraseKey) {
  final takeIds = {for (final take in takes) take.id};

  return {
    for (final tag in context.source.tags)
      if (tag.phraseKey == phraseKey && takeIds.contains(tag.takeId)) tag.takeId,
  }.length;
}

/// Get the numbers of the sequences that have a take this day and, according to [isFinished], were
/// or were not finished: every live shot validated and the latest take of the sequence made this
/// day.
List<String> _sequencesOf(
  OcptScriptReportContext context,
  OcptScriptReportDayData data, {
  required bool isFinished,
}) {
  final numbers = <String>[];
  for (final sequence in context.sequences) {
    if (sequence is! OcptSceneShotSequence ||
        !sequence.shots.any((shot) => data.takesOf(shot.id).isNotEmpty)) {
      continue;
    }

    if (_isFinished(context, data, sequence) == isFinished) {
      numbers.add(sequence.displaySceneNumber);
    }
  }

  return numbers;
}

/// Tell whether [sequence] was finished this day.
bool _isFinished(
  OcptScriptReportContext context,
  OcptScriptReportDayData data,
  OcptSceneShotSequence sequence,
) {
  if (sequence.shots.any((OcptShot shot) => shot.status != OcptShotStatus.shot)) {
    return false;
  }

  OcptTake? latest;
  for (final shot in sequence.shots) {
    for (final take in context.source.takesByShotId[shot.id] ?? const <OcptTake>[]) {
      if (latest == null || ocptScriptReportTakeOrder(take, latest) > 0) {
        latest = take;
      }
    }
  }

  return latest != null && latest.shootingDayId == data.day.id;
}

/// Get the devices of [media] that have a line on one of [takes], each with the reels those lines
/// sit on in the order the takes were made, cameras then recorders. When the crew tracks its cards,
/// a reel that carries one names it and says where it stands.
List<OcptScriptReportDeviceReels> _reelsOf(OcptOnSetMedia media, List<OcptTake> takes) {
  final rankOfTake = {for (final (index, take) in takes.indexed) take.id: index};
  final result = <OcptScriptReportDeviceReels>[];

  for (final kind in OcptRecordingDeviceKind.values) {
    for (final device in media.devices.where((device) => device.kind == kind)) {
      final lines = [
        for (final line in media.lines)
          if (line.deviceId == device.id && rankOfTake.containsKey(line.takeId)) line,
      ]..sort((a, b) => rankOfTake[a.takeId]!.compareTo(rankOfTake[b.takeId]!));
      if (lines.isEmpty) {
        continue;
      }

      final loadIds = <String>[];
      for (final line in lines) {
        final loadId = line.loadId;
        if (loadId != null && media.loadOf(loadId) != null && !loadIds.contains(loadId)) {
          loadIds.add(loadId);
        }
      }

      result.add(
        OcptScriptReportDeviceReels(
          deviceLabel: device.label,
          kind: kind,
          reels: [for (final loadId in loadIds) _reelOf(media, device.id, loadId)],
        ),
      );
    }
  }

  return result;
}

/// Describe the reel [loadId] of the device [deviceId].
OcptScriptReportReel _reelOf(OcptOnSetMedia media, String deviceId, String loadId) {
  final load = media.loadOf(loadId)!;
  final card = media.tracksMediaOffload ? media.cardOf(load.cardId) : null;
  if (card == null) {
    return OcptScriptReportReel(label: load.label);
  }

  final OcptScriptReportReelState state;
  if (load.offloadedAt != null) {
    state = OcptScriptReportReelState.offloaded;
  } else if (ocptCurrentReelOf(deviceId, media.loads)?.id == load.id) {
    state = OcptScriptReportReelState.inDevice;
  } else {
    state = OcptScriptReportReelState.toOffload;
  }

  return OcptScriptReportReel(
    label: load.label,
    cardLabel: card.label,
    state: state,
    copyCount: load.offloadedAt == null ? 0 : (load.backupCount < 1 ? 1 : load.backupCount),
  );
}
