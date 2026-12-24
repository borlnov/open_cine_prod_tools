// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_new_take_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Plan the first take of `shot-1` over [media].
OcptNewTakePlan _plan(OcptOnSetMedia media, {OcptSoundOnlyKind? soundOnlyKind}) => ocptPlanNewTake(
  shot: (id: 'shot-1', isMos: false, soundOnlyKind: soundOnlyKind, framing: '', sceneId: null),
  slateCode: '1/1',
  shotTakes: const [],
  shootingDayId: 'day-1',
  basis: (
    media: media,
    recordedAtByTakeId: {'old-take': DateTime.utc(2026, 8, 9)},
    dayDate: DateTime.utc(2026, 8, 10),
    now: DateTime.utc(2026, 8, 10, 9),
  ),
);

/// Run the tests of the plan of a new take.
void main() {
  test('a project with no device plans a camera and a sound recorder, each with its line', () {
    final plan = _plan(OcptOnSetMedia.empty);

    final kinds = plan.media.devices.map((device) => device.kind).toSet();
    expect(kinds, {OcptRecordingDeviceKind.camera, OcptRecordingDeviceKind.soundRecorder});
    expect(plan.media.linesOf(plan.take.id), hasLength(2));
    expect(plan.take.verdict, OcptTakeVerdict.undecided);
    expect(plan.take.takeNumber, 1);
  });

  test('a sound-only shot is planned with recorder lines alone', () {
    final plan = _plan(OcptOnSetMedia.empty, soundOnlyKind: OcptSoundOnlyKind.ambience);

    final lines = plan.media.linesOf(plan.take.id);
    expect(lines, hasLength(1));
    expect(plan.media.deviceOf(lines.single.deviceId)!.kind, OcptRecordingDeviceKind.soundRecorder);
  });

  test('planning is pure: the media given is left as it was', () {
    final before = _plan(OcptOnSetMedia.empty);
    final again = _plan(OcptOnSetMedia.empty);

    expect(
      [for (final line in before.media.lines) line.fileNumber],
      [for (final line in again.media.lines) line.fileNumber],
    );
  });

  test('an offloaded reel opens the next free label, which a card change then proposes', () {
    const camera = OcptRecordingDevice(
      id: 'cam',
      kind: OcptRecordingDeviceKind.camera,
      label: 'A',
      numbering: OcptFileNumbering.sequential,
      sortKey: 'a',
    );
    final offloaded = OcptMediaLoad(
      id: 'load-1',
      deviceId: 'cam',
      label: 'A001',
      mountedAt: DateTime.utc(2026, 8, 9),
      cardId: 'card-1',
      shootingDayId: 'day-0',
      offloadedAt: DateTime.utc(2026, 8, 9, 20),
      offloadedBy: 'DIT',
      backupCount: 2,
    );
    const line = OcptTakeMedia(
      id: 'line-1',
      takeId: 'old-take',
      deviceId: 'cam',
      loadId: 'load-1',
      fileNumber: 'A0042',
      lens: '',
      elementId: null,
      isVerified: false,
      verdict: OcptTakeVerdict.undecided,
    );
    final media = OcptOnSetMedia(devices: const [camera], loads: [offloaded], lines: const [line]);

    final plan = _plan(media);
    final opened = plan.media.loads
        .where((load) => load.deviceId == 'cam' && load.id != offloaded.id)
        .single;
    final proposed = ocptReelProposedForCardChange(
      device: camera,
      loads: plan.media.loads,
      lines: plan.media.lines,
      isBetweenTakes: false,
    );

    // The reel the creation opens carries no card yet: the change of card attaches the card to it,
    // under the very label it proposes, so the two never open two reels.
    expect(opened.label, isNot('A001'));
    expect(opened.cardId, isNull);
    expect(proposed, opened.label);
  });

  test(
    'an offloaded day folder is followed by one of the same day, whatever the next day holds',
    () {
      const recorder = OcptRecordingDevice(
        id: 'rec',
        kind: OcptRecordingDeviceKind.soundRecorder,
        label: 'MixPre',
        numbering: OcptFileNumbering.sequential,
        sortKey: 'a',
      );
      final offloaded = OcptMediaLoad(
        id: 'folder-1',
        deviceId: 'rec',
        label: '260810',
        mountedAt: DateTime.utc(2026, 8, 10, 7),
        shootingDayId: 'day-1',
        offloadedAt: DateTime.utc(2026, 8, 10, 8),
        offloadedBy: 'DIT',
        backupCount: 2,
      );
      final ofTheNextDay = OcptMediaLoad(
        id: 'folder-2',
        deviceId: 'rec',
        label: '260811',
        mountedAt: DateTime.utc(2026, 8, 10, 8, 30),
        cardId: 'card-2',
        shootingDayId: 'day-2',
      );
      const line = OcptTakeMedia(
        id: 'line-1',
        takeId: 'old-take',
        deviceId: 'rec',
        loadId: 'folder-1',
        fileNumber: '0042',
        lens: '',
        elementId: null,
        isVerified: false,
        verdict: OcptTakeVerdict.undecided,
      );

      final plan = _plan(
        OcptOnSetMedia(
          devices: const [recorder],
          loads: [offloaded, ofTheNextDay],
          lines: const [line],
        ),
        soundOnlyKind: OcptSoundOnlyKind.ambience,
      );

      final folderId = plan.media.linesOf(plan.take.id).single.loadId;
      expect(plan.media.loadOf(folderId)!.label, '260810-2');
    },
  );

  test('the lines of a take not yet written carry the camera body of the previous one', () {
    const camera = OcptRecordingDevice(
      id: 'cam',
      kind: OcptRecordingDeviceKind.camera,
      label: 'A',
      numbering: OcptFileNumbering.sequential,
      sortKey: 'a',
    );
    const line = OcptTakeMedia(
      id: 'line-1',
      takeId: 'old-take',
      deviceId: 'cam',
      loadId: null,
      fileNumber: 'C001',
      lens: '',
      elementId: 'body-1',
      isVerified: false,
      verdict: OcptTakeVerdict.undecided,
    );

    final plan = _plan(const OcptOnSetMedia(devices: [camera], loads: [], lines: [line]));

    expect(plan.steps.whereType<OcptPlannedLine>().first.elementId, 'body-1');
    expect(plan.media.lineOf(plan.take.id, 'cam')!.elementId, 'body-1');
  });
}
