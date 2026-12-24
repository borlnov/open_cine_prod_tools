// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Get the deterministic id of the device of [kind] at [ordinal] (0 for the first of its kind).
String ocptRecordingDeviceId(OcptRecordingDeviceKind kind, int ordinal) =>
    ocptDeterministicLinkId(tableName: 'recording_devices', parentIds: [kind.name, '$ordinal']);

/// Get the deterministic id of the reel [label] of the device [deviceId].
String ocptMediaLoadId(String deviceId, String label) =>
    ocptDeterministicLinkId(tableName: 'media_loads', parentIds: [deviceId, label]);

/// Get the deterministic id of the line of the device [deviceId] on the take [takeId].
String ocptTakeMediaLineId(String takeId, String deviceId) =>
    ocptDeterministicLinkId(tableName: 'take_media', parentIds: [takeId, deviceId]);

/// One row a plan has written, in the order it has to be written.
sealed class OcptMediaPlanStep extends Equatable {
  /// Class constructor
  const OcptMediaPlanStep();
}

/// A device the plan declares: the first camera `A` of a project that has none, or the first sound
/// recorder `Son`.
class OcptPlannedDevice extends OcptMediaPlanStep {
  /// The kind of the device.
  final OcptRecordingDeviceKind kind;

  /// The ordinal of the device among those of its kind, which its id is made of.
  final int ordinal;

  /// The short name of the device.
  final String label;

  /// The sort key of the device among those of its kind.
  final String sortKey;

  /// Get the id the device is written under.
  String get id => ocptRecordingDeviceId(kind, ordinal);

  /// Class constructor
  const OcptPlannedDevice({
    required this.kind,
    required this.ordinal,
    required this.label,
    required this.sortKey,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptPlannedDevice(kind: $kind, ordinal: $ordinal, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [kind, ordinal, label, sortKey];
}

/// A reel the plan opens, or takes over: written as a fresh reel when none of that label exists,
/// brought back when it was deleted, left as it is otherwise except for the day it had none of and
/// the card it is given.
class OcptPlannedLoad extends OcptMediaPlanStep {
  /// The id of the device the reel belongs to.
  final String deviceId;

  /// The label of the reel.
  final String label;

  /// The day the reel is opened on.
  final String? shootingDayId;

  /// The card the reel sits on, or null for none.
  final String? cardId;

  /// Get the id the reel is written under.
  String get id => ocptMediaLoadId(deviceId, label);

  /// Class constructor
  const OcptPlannedLoad({
    required this.deviceId,
    required this.label,
    required this.shootingDayId,
    required this.cardId,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptPlannedLoad(deviceId: $deviceId, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [deviceId, label, shootingDayId, cardId];
}

/// A line of a device on a take, born unverified and with no verdict.
class OcptPlannedLine extends OcptMediaPlanStep {
  /// The id of the take the line is on.
  final String takeId;

  /// The id of the device the line is of.
  final String deviceId;

  /// The id of the reel the line sits on, or null for none.
  final String? loadId;

  /// The number proposed for the file.
  final String fileNumber;

  /// The lens carried on from the previous line of the device.
  final String lens;

  /// The id of the camera body carried on from the previous line of the device.
  final String? elementId;

  /// Class constructor
  const OcptPlannedLine({
    required this.takeId,
    required this.deviceId,
    required this.loadId,
    required this.fileNumber,
    required this.lens,
    required this.elementId,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptPlannedLine(takeId: $takeId, deviceId: $deviceId, fileNumber: $fileNumber)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [takeId, deviceId, loadId, fileNumber, lens, elementId];
}

/// What a plan reads of the project to plan from: the recording devices as the mode knows them,
/// when each live take was recorded, and the date of the day the take is made on.
typedef OcptMediaPlanBasis = ({
  OcptOnSetMedia media,
  Map<String, DateTime> recordedAtByTakeId,
  DateTime? dayDate,
  DateTime now,
});

/// The rows a plan writes, and the recording devices as they stand once it is written.
class OcptMediaPlan extends Equatable {
  /// The rows to write, in order.
  final List<OcptMediaPlanStep> steps;

  /// The recording devices once [steps] are written.
  final OcptOnSetMedia media;

  /// Class constructor
  const OcptMediaPlan({required this.steps, required this.media});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaPlan(steps: ${steps.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [steps, media];
}

/// The rows of a new take: the take itself, then what its devices owe it.
class OcptNewTakePlan extends OcptMediaPlan {
  /// The take as it will be written.
  final OcptTake take;

  /// The code of the take's shot (`2/3`).
  final String slateCode;

  /// Class constructor
  const OcptNewTakePlan({
    required this.take,
    required this.slateCode,
    required super.steps,
    required super.media,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, take, slateCode];
}

/// What a plan reads of the shot a take is made of.
typedef OcptNewTakeShot = ({
  String id,
  bool isMos,
  OcptSoundOnlyKind? soundOnlyKind,
  String framing,
  String? sceneId,
});

/// Plan the next take of [shot], made on [shootingDayId]: the take and the lines of the recording
/// devices it is born with, from what the project holds now.
///
/// [shotTakes] are the live takes of the shot (an improvised sound-only take is not one of them),
/// whose highest number plus one is the number of the take, or [skipTo] when that is strictly
/// higher ([ocptNextTakeNumber]), or [takeNumber] when it is given, whatever the other takes hold.
/// The first take of a shot has sound as the shot list plans it, a later one follows the take
/// before it; and the lines come from [ocptPlanTakeLines]. A planned sound-only shot is given
/// recorder lines alone, which no picture device has a say in.
///
/// This is the one rule both the display of the first take of the shot being shot and its creation
/// read: the first one from what the mode holds, the second from what the transaction reads, so
/// that what is shown is what the first gesture writes.
OcptNewTakePlan ocptPlanNewTake({
  required OcptNewTakeShot shot,
  required String slateCode,
  required List<OcptTake> shotTakes,
  required String shootingDayId,
  required OcptMediaPlanBasis basis,
  int? skipTo,
  int? takeNumber,
}) {
  final live = [
    for (final take in shotTakes)
      if (!take.isImprovisedSoundOnly) take,
  ]..sort((a, b) => a.takeNumber.compareTo(b.takeNumber));
  final isSoundOnly = shot.soundOnlyKind != null;
  final isMos = live.isEmpty ? shot.isMos : live.last.isMos;
  final number =
      takeNumber ??
      ocptNextTakeNumber(liveNumbers: [for (final take in live) take.takeNumber], skipTo: skipTo);
  final id = ocptTakeId(shotId: shot.id, takeNumber: number);
  final take = OcptTake(
    id: id,
    kind: isSoundOnly ? OcptTakeKind.soundOnly : OcptTakeKind.picture,
    soundOnlyKind: shot.soundOnlyKind,
    shotId: shot.id,
    label: isSoundOnly ? shot.framing : '',
    sceneIds: [if (isSoundOnly && shot.sceneId != null) shot.sceneId!],
    takeNumber: number,
    shootingDayId: shootingDayId,
    verdict: OcptTakeVerdict.undecided,
    isCircled: false,
    isMos: isMos,
    durationMs: null,
    recordedAt: basis.now,
  );
  final lines = isSoundOnly
      ? ocptPlanRecorderLines(
          basis: basis,
          takeId: id,
          takeNumber: number,
          shootingDayId: shootingDayId,
          slateCode: slateCode,
        )
      : ocptPlanTakeLines(
          basis: basis,
          takeId: id,
          takeNumber: number,
          shootingDayId: shootingDayId,
          slateCode: slateCode,
          hasSound: !isMos,
        );

  return OcptNewTakePlan(take: take, slateCode: slateCode, steps: lines.steps, media: lines.media);
}

/// Plan the lines the new take [takeId], number [takeNumber] of the shot coded [slateCode] and made
/// on [shootingDayId], is born with.
///
/// **Cameras** get one line each if they had one on the previous take, or the first camera alone
/// while no take has any. **Sound recorders** get a line each when the take [hasSound], and none
/// when it has not: a take without sound leaves the counter of a recorder where it was. A
/// recorder follows the take with sound recorded last that had a line of one, so a recorder
/// taken off a take comes back with the next; while the project has no recorder, the first take
/// with sound declares the first, "Son".
///
/// The take must not be written yet, or its own lines must not exist: the previous take is read
/// among every other live take.
OcptMediaPlan ocptPlanTakeLines({
  required OcptMediaPlanBasis basis,
  required String takeId,
  required int takeNumber,
  required String shootingDayId,
  required String slateCode,
  required bool hasSound,
}) {
  final work = _OcptMediaWork(basis, takeId: takeId, shootingDayId: shootingDayId);
  work.planCameras(takeNumber: takeNumber, slateCode: slateCode);
  if (hasSound) {
    work.planRecorders(takeNumber: takeNumber, slateCode: slateCode, isSoundOnly: false);
  }

  return work.result();
}

/// Plan the lines of the sound recorders of the take [takeId] (see [ocptPlanTakeLines]), declaring
/// the first recorder when the project has none. A sound-only take ([isSoundOnly]) is given
/// recorder lines alone and has no slate: a recorder naming its files after it is proposed the
/// prefix of its last number and the rest is left to type.
OcptMediaPlan ocptPlanRecorderLines({
  required OcptMediaPlanBasis basis,
  required String takeId,
  required int takeNumber,
  required String shootingDayId,
  required String slateCode,
  bool isSoundOnly = false,
}) {
  final work = _OcptMediaWork(basis, takeId: takeId, shootingDayId: shootingDayId);
  work.planRecorders(takeNumber: takeNumber, slateCode: slateCode, isSoundOnly: isSoundOnly);

  return work.result();
}

/// Plan the line of the sound recorder [recorder] on the take [takeId]: in the folder of the take's
/// day, numbered after its last line (or `0001` when it has none), or named after the slate when
/// the recorder numbers that way. The last line of the recorder is the one of the other takes
/// recorded last, whichever shot it was on.
OcptMediaPlan ocptPlanRecorderLine({
  required OcptMediaPlanBasis basis,
  required OcptRecordingDevice recorder,
  required String takeId,
  required int takeNumber,
  required String shootingDayId,
  required String slateCode,
  bool isSoundOnly = false,
}) {
  final work = _OcptMediaWork(basis, takeId: takeId, shootingDayId: shootingDayId);
  work.planRecorderLine(
    recorder,
    takeNumber: takeNumber,
    slateCode: slateCode,
    isSoundOnly: isSoundOnly,
  );

  return work.result();
}

/// Plan the line [proposed] of the camera [camera] on the take [takeId], after the line the camera
/// had before.
///
/// The reel carries on, unless the camera was given another one since: a card mounted after the
/// take of its last line sends the take to that reel, whose counter follows the last file on it
/// (the first clip when it has none). Otherwise a reel that was offloaded is left behind: the
/// card is out of the camera, so the take goes to the reel that follows (`A003` gives `A004`), and
/// its counter restarts at the first clip when the camera counts on.
OcptMediaPlan ocptPlanCameraLine({
  required OcptMediaPlanBasis basis,
  required OcptProposedMediaLine proposed,
  required OcptRecordingDevice camera,
  required String takeId,
  required String shootingDayId,
}) {
  final work = _OcptMediaWork(basis, takeId: takeId, shootingDayId: shootingDayId);
  work.planProposedCameraLine(proposed, camera);

  return work.result();
}

/// Plan the line of the camera [camera] on the take [takeId] when it has no line before: on the
/// reel mounted since, or on the one that follows an offloaded reel, or on its first one, numbered
/// after the slate or as the first clip.
OcptMediaPlan ocptPlanFirstCameraLine({
  required OcptMediaPlanBasis basis,
  required OcptRecordingDevice camera,
  required String takeId,
  required int takeNumber,
  required String shootingDayId,
  required String slateCode,
}) {
  final work = _OcptMediaWork(basis, takeId: takeId, shootingDayId: shootingDayId);
  work.planFirstLineOf(camera, takeNumber: takeNumber, slateCode: slateCode);

  return work.result();
}

/// Get the number that follows the file the reel [reelId] was last written with, among [lines] (the
/// live lines of the takes that count), or null when no line is on that reel. [recordedAtOf] tells
/// when a take was recorded.
String? ocptNumberAfterLastFileOf({
  required Iterable<OcptTakeMedia> lines,
  required String reelId,
  required DateTime Function(String takeId) recordedAtOf,
}) {
  final onReel = [
    for (final line in lines)
      if (line.loadId == reelId) line,
  ];
  if (onReel.isEmpty) {
    return null;
  }

  final last = onReel.reduce(
    (a, b) => ocptTakeComesBefore(a.takeId, b.takeId, recordedAtOf) ? b : a,
  );

  return ocptIncrementTrailingNumber(last.fileNumber);
}

/// The recording devices as a plan changes them, one step after the other: a private working copy
/// of what the plan reads, which each step both applies and records.
class _OcptMediaWork {
  /// What the plan reads.
  final OcptMediaPlanBasis basis;

  /// The id of the take the plan is about.
  final String takeId;

  /// The id of the day the take is made on.
  final String shootingDayId;

  /// The live devices, as the plan has them.
  final List<OcptRecordingDevice> devices;

  /// The live reels, as the plan has them.
  final List<OcptMediaLoad> loads;

  /// The live lines of the live takes other than [takeId]: what the numbers follow, whichever
  /// lines the plan adds to the take itself.
  final List<OcptTakeMedia> lines;

  /// The lines the plan adds to the take [takeId].
  final List<OcptTakeMedia> plannedLines = [];

  /// The ids of every device row, live or deleted: an id is never reused.
  final Set<String> knownDeviceIds;

  /// The steps taken so far.
  final List<OcptMediaPlanStep> steps = [];

  /// Class constructor
  _OcptMediaWork(this.basis, {required this.takeId, required this.shootingDayId})
    : devices = [...basis.media.devices],
      loads = [...basis.media.loads],
      lines = [
        for (final line in basis.media.lines)
          if (line.takeId != takeId) line,
      ],
      knownDeviceIds = {
        ...basis.media.deletedDeviceIds,
        for (final device in basis.media.devices) device.id,
      };

  /// Get when the take [id] was recorded: the epoch when it is not known.
  DateTime recordedAtOf(String id) =>
      basis.recordedAtByTakeId[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// Get the live devices of [kind], in the order the crew sees them.
  List<OcptRecordingDevice> devicesOf(OcptRecordingDeviceKind kind) => [
    for (final device in devices)
      if (device.kind == kind) device,
  ]..sort((a, b) => a.sortKey.compareTo(b.sortKey));

  /// Get the live reels of the device [deviceId].
  List<OcptMediaLoad> loadsOf(String deviceId) => [
    for (final load in loads)
      if (load.deviceId == deviceId) load,
  ];

  /// Get the live lines of the device [deviceId].
  List<OcptTakeMedia> linesOfDevice(String deviceId) => [
    for (final line in lines)
      if (line.deviceId == deviceId) line,
  ];

  /// Get the id of the take of [lines] recorded last, or null when there is none.
  String? lastTakeOf(List<OcptTakeMedia> lines) => lines.isEmpty
      ? null
      : lines
            .map((line) => line.takeId)
            .reduce((a, b) => ocptTakeComesBefore(a, b, recordedAtOf) ? b : a);

  /// Get the reel the device [deviceId] goes on with when one was mounted since its last line.
  OcptMediaLoad? reelMountedSinceLastLine(String deviceId) {
    final last = lastTakeOf(linesOfDevice(deviceId));

    return ocptReelMountedAfterLastLine(
      loads: loadsOf(deviceId),
      lastLineRecordedAt: last == null ? null : recordedAtOf(last),
    );
  }

  /// Get the number that follows the file the reel [reelId] was last written with, or null when no
  /// line is on that reel.
  String? numberAfterLastFileOf(String reelId) =>
      ocptNumberAfterLastFileOf(lines: lines, reelId: reelId, recordedAtOf: recordedAtOf);

  /// Declare a device of [kind] called [label], and answer its id.
  String planDevice(OcptRecordingDeviceKind kind, String label) {
    var ordinal = 0;
    while (knownDeviceIds.contains(ocptRecordingDeviceId(kind, ordinal))) {
      ordinal++;
    }
    final existing = devicesOf(kind);
    final step = OcptPlannedDevice(
      kind: kind,
      ordinal: ordinal,
      label: label,
      sortKey: ocptFractionalKeyBetween(before: existing.isEmpty ? null : existing.last.sortKey),
    );
    steps.add(step);
    knownDeviceIds.add(step.id);
    devices.add(
      OcptRecordingDevice(
        id: step.id,
        kind: kind,
        label: label,
        numbering: OcptFileNumbering.sequential,
        sortKey: step.sortKey,
      ),
    );

    return step.id;
  }

  /// Open the reel [label] of the device [deviceId] on [day], on the card [cardId] when it is
  /// given, and answer its id. A reel of that label that is live is left as it is, except for its
  /// card, which [cardId] replaces, and for its day, which [day] gives when it had none.
  String planLoad(String deviceId, String label, String? day, {String? cardId}) {
    steps.add(
      OcptPlannedLoad(deviceId: deviceId, label: label, shootingDayId: day, cardId: cardId),
    );
    final id = ocptMediaLoadId(deviceId, label);
    final index = loads.indexWhere((load) => load.id == id);
    if (index < 0) {
      loads.add(
        OcptMediaLoad(
          id: id,
          deviceId: deviceId,
          label: label,
          mountedAt: basis.now,
          cardId: cardId,
          shootingDayId: day,
        ),
      );
    } else {
      final current = loads[index];
      loads[index] = OcptMediaLoad(
        id: id,
        deviceId: deviceId,
        label: label,
        mountedAt: current.mountedAt,
        cardId: cardId ?? current.cardId,
        shootingDayId: current.shootingDayId ?? day,
        offloadedAt: current.offloadedAt,
        offloadedBy: current.offloadedBy,
        backupCount: current.backupCount,
      );
    }

    return id;
  }

  /// Get the id of the reel the device [deviceId] goes on with once the reel it was on is
  /// offloaded: the latest of [own] when that one is still open, otherwise the following one,
  /// opened on the day of the take with no card. A label one of [own] already carries is passed
  /// over, since a reel number is never reused.
  ///
  /// [own] is the reels of the device the choice is made among: all of a camera's, and the folders
  /// of the take's day alone for a recorder, whose folders each belong to a day.
  String reelAfterOffload(
    String deviceId,
    List<OcptMediaLoad> own,
    String Function(String label) nextLabelOf,
  ) {
    final latest = ocptLatestReel(own)!;
    if (latest.offloadedAt == null) {
      return latest.id;
    }

    return planLoad(
      deviceId,
      ocptNextFreeReelLabel(
        latestLabel: latest.label,
        usedLabels: [for (final load in own) load.label],
        nextLabelOf: nextLabelOf,
      ),
      shootingDayId,
    );
  }

  /// Plan the line of [deviceId] on the take, as a fresh line: unverified, with no verdict. The
  /// reel it sits on takes the day of the take when it had none.
  void planLine({
    required String deviceId,
    required String? loadId,
    required String fileNumber,
    required String lens,
    required String? elementId,
  }) {
    steps.add(
      OcptPlannedLine(
        takeId: takeId,
        deviceId: deviceId,
        loadId: loadId,
        fileNumber: fileNumber,
        lens: lens,
        elementId: elementId,
      ),
    );
    final reel = loadId == null ? null : loads.indexWhere((load) => load.id == loadId);
    if (reel != null && reel >= 0 && loads[reel].shootingDayId == null) {
      final current = loads[reel];
      loads[reel] = OcptMediaLoad(
        id: current.id,
        deviceId: current.deviceId,
        label: current.label,
        mountedAt: current.mountedAt,
        cardId: current.cardId,
        shootingDayId: shootingDayId,
        offloadedAt: current.offloadedAt,
        offloadedBy: current.offloadedBy,
        backupCount: current.backupCount,
      );
    }
    final id = ocptTakeMediaLineId(takeId, deviceId);
    plannedLines.removeWhere((line) => line.id == id);
    plannedLines.add(
      OcptTakeMedia(
        id: id,
        takeId: takeId,
        deviceId: deviceId,
        loadId: loadId,
        fileNumber: fileNumber,
        lens: lens,
        elementId: elementId,
        isVerified: false,
        verdict: OcptTakeVerdict.undecided,
      ),
    );
  }

  /// Plan the line of [camera] proposed after its previous one.
  void planProposedCameraLine(OcptProposedMediaLine proposed, OcptRecordingDevice camera) {
    final own = loadsOf(camera.id);
    final mounted = reelMountedSinceLastLine(camera.id);
    final isSequential = camera.numbering == OcptFileNumbering.sequential;
    if (mounted != null && mounted.id != proposed.loadId) {
      planLine(
        deviceId: camera.id,
        loadId: mounted.id,
        fileNumber: isSequential
            ? numberAfterLastFileOf(mounted.id) ?? ocptRestartedFileNumber(proposed.fileNumber)
            : proposed.fileNumber,
        lens: proposed.lens,
        elementId: proposed.elementId,
      );

      return;
    }

    final reelIsClosed = own.any((load) => load.id == proposed.loadId && load.offloadedAt != null);
    final loadId = reelIsClosed
        ? reelAfterOffload(camera.id, loadsOf(camera.id), ocptNextReelLabel)
        : proposed.loadId;
    planLine(
      deviceId: camera.id,
      loadId: loadId,
      fileNumber: reelIsClosed && isSequential
          ? ocptRestartedFileNumber(proposed.fileNumber)
          : proposed.fileNumber,
      lens: proposed.lens,
      elementId: proposed.elementId,
    );
  }

  /// Plan the line of [camera] when no line of it exists: the first one of the camera.
  void planFirstLineOf(
    OcptRecordingDevice camera, {
    required int takeNumber,
    required String slateCode,
  }) {
    final own = loadsOf(camera.id);
    final mounted = reelMountedSinceLastLine(camera.id);
    final String reelId;
    if (mounted != null) {
      reelId = mounted.id;
    } else if (own.isEmpty) {
      reelId = planLoad(camera.id, ocptFirstReelLabel(camera.label), shootingDayId);
    } else {
      reelId = reelAfterOffload(camera.id, loadsOf(camera.id), ocptNextReelLabel);
    }
    planLine(
      deviceId: camera.id,
      loadId: reelId,
      fileNumber: camera.numbering == OcptFileNumbering.slate
          ? ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber)
          : ocptFirstClipNumber,
      lens: '',
      elementId: null,
    );
  }

  /// Plan the lines of the cameras of the new take.
  void planCameras({required int takeNumber, required String slateCode}) {
    final cameras = devicesOf(OcptRecordingDeviceKind.camera);
    final cameraIds = {for (final camera in cameras) camera.id};
    final rank = {for (var index = 0; index < cameras.length; index++) cameras[index].id: index};
    final known = [
      for (final line in lines)
        if (cameraIds.contains(line.deviceId)) line,
    ]..sort((a, b) => rank[a.deviceId]!.compareTo(rank[b.deviceId]!));
    final proposed = ocptProposeMediaLines(
      lines: known,
      recordedAtOf: recordedAtOf,
      numberingOf: {for (final camera in cameras) camera.id: camera.numbering},
      slateNumber: ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber),
    );
    if (proposed.isNotEmpty) {
      for (final line in proposed) {
        planProposedCameraLine(line, cameras.firstWhere((camera) => camera.id == line.deviceId));
      }

      return;
    }

    // No take has a line: the first camera of the project, A, is the one to record.
    final first = cameras.isEmpty ? null : cameras.first;
    final firstId = first?.id ?? planDevice(OcptRecordingDeviceKind.camera, 'A');
    planFirstLineOf(
      devices.firstWhere((device) => device.id == firstId),
      takeNumber: takeNumber,
      slateCode: slateCode,
    );
  }

  /// Plan the lines of the sound recorders of the take.
  void planRecorders({
    required int takeNumber,
    required String slateCode,
    required bool isSoundOnly,
  }) {
    var recorders = devicesOf(OcptRecordingDeviceKind.soundRecorder);
    if (recorders.isEmpty) {
      planDevice(OcptRecordingDeviceKind.soundRecorder, ocptFirstRecorderLabel);
      recorders = devicesOf(OcptRecordingDeviceKind.soundRecorder);
    }

    final recorderIds = {for (final recorder in recorders) recorder.id};
    final known = [
      for (final line in lines)
        if (recorderIds.contains(line.deviceId)) line,
    ];
    final previous = lastTakeOf(known);
    final followed = <String>{
      if (previous != null)
        for (final line in known)
          if (line.takeId == previous) line.deviceId,
    };
    for (final recorder in recorders) {
      if (followed.isNotEmpty && !followed.contains(recorder.id)) {
        continue;
      }

      planRecorderLine(
        recorder,
        takeNumber: takeNumber,
        slateCode: slateCode,
        isSoundOnly: isSoundOnly,
      );
    }
  }

  /// Plan the line of the sound recorder [recorder].
  void planRecorderLine(
    OcptRecordingDevice recorder, {
    required int takeNumber,
    required String slateCode,
    required bool isSoundOnly,
  }) {
    final own = linesOfDevice(recorder.id);
    final lastTake = lastTakeOf(own);
    final last = lastTake == null ? null : own.firstWhere((line) => line.takeId == lastTake);
    final lastFolder = last?.loadId == null
        ? null
        : loads.where((load) => load.id == last!.loadId).firstOrNull?.label;
    final dayLabel = ocptDayFolderLabel(basis.dayDate ?? basis.now);
    final proposed = ocptProposeRecorderLine(
      numbering: recorder.numbering,
      dayFolderLabel: dayLabel,
      lastFolderLabel: lastFolder,
      lastNumber: last?.fileNumber,
      slateNumber: isSoundOnly
          ? ocptSoundOnlySlatePrefix(last?.fileNumber)
          : ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber),
    );
    // A folder that was offloaded is closed: the next take opens the following one of the day.
    final recorderLoads = loadsOf(recorder.id);
    final ofTheDay = [
      for (final load in recorderLoads)
        if (ocptDayFolderBase(load.label) == dayLabel) load,
    ];
    final folderIsClosed =
        proposed.continuesFolder &&
        ofTheDay.any((load) => load.id == last?.loadId && load.offloadedAt != null);
    final mounted = reelMountedSinceLastLine(recorder.id);
    final String folderId;
    if (mounted != null && ocptDayFolderBase(mounted.label) == dayLabel) {
      // A card mounted since the last take, in a folder of the take's day, is the one to go on.
      folderId = mounted.id;
    } else if (folderIsClosed) {
      folderId = reelAfterOffload(recorder.id, ofTheDay, ocptNextDayFolderLabel);
    } else if (proposed.continuesFolder && last?.loadId != null) {
      folderId = last!.loadId!;
    } else {
      // The day changed since a card was mounted: when nothing was recorded in its folder yet, the
      // folder of the new day takes the card over.
      final card = mounted != null && !lines.any((line) => line.loadId == mounted.id)
          ? mounted.cardId
          : null;
      folderId = planLoad(recorder.id, proposed.folderLabel, shootingDayId, cardId: card);
    }
    planLine(
      deviceId: recorder.id,
      loadId: folderId,
      fileNumber: proposed.fileNumber,
      lens: '',
      elementId: null,
    );
  }

  /// Get what the plan comes to: its steps, and the recording devices once they are written.
  OcptMediaPlan result() {
    final media = basis.media;
    final sorted = [...devices]
      ..sort((a, b) {
        final byKind = a.kind.index.compareTo(b.kind.index);

        return byKind != 0 ? byKind : a.sortKey.compareTo(b.sortKey);
      });

    return OcptMediaPlan(
      steps: List.unmodifiable(steps),
      media: OcptOnSetMedia(
        devices: sorted,
        loads: loads,
        lines: [
          ...lines,
          for (final line in basis.media.lines)
            if (line.takeId == takeId && !plannedLines.any((planned) => planned.id == line.id))
              line,
          ...plannedLines,
        ],
        inputs: media.inputs,
        wearers: media.wearers,
        cards: media.cards,
        tracksMediaOffload: media.tracksMediaOffload,
        deletedDeviceIds: knownDeviceIds.difference({for (final d in devices) d.id}),
      ),
    );
  }
}
