// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Run the tests of the rules of the sound-only takes.
void main() {
  group('ocptSoundOnlyTakeId', () {
    test('is stable and differs per day and per number', () {
      final first = ocptSoundOnlyTakeId(shootingDayId: 'day-1', takeNumber: 1);

      expect(first, ocptSoundOnlyTakeId(shootingDayId: 'day-1', takeNumber: 1));
      expect(first, isNot(ocptSoundOnlyTakeId(shootingDayId: 'day-1', takeNumber: 2)));
      expect(first, isNot(ocptSoundOnlyTakeId(shootingDayId: 'day-2', takeNumber: 1)));
    });
  });

  group('ocptIsImprovisedSoundOnlyTake', () {
    test('a picture take never is', () {
      expect(
        ocptIsImprovisedSoundOnlyTake(
          kind: OcptTakeKind.picture,
          id: ocptTakeId(shotId: 'shot-1', takeNumber: 1),
          shotId: 'shot-1',
          takeNumber: 1,
        ),
        isFalse,
      );
    });

    test('a sound-only take keyed like a take of its shot is planned', () {
      expect(
        ocptIsImprovisedSoundOnlyTake(
          kind: OcptTakeKind.soundOnly,
          id: ocptTakeId(shotId: 'shot-1', takeNumber: 2),
          shotId: 'shot-1',
          takeNumber: 2,
        ),
        isFalse,
      );
    });

    test('a sound-only take with another key, or without a shot, is improvised', () {
      final id = ocptSoundOnlyTakeId(shootingDayId: 'day-1', takeNumber: 1);

      expect(
        ocptIsImprovisedSoundOnlyTake(
          kind: OcptTakeKind.soundOnly,
          id: id,
          shotId: 'shot-1',
          takeNumber: 1,
        ),
        isTrue,
      );
      expect(
        ocptIsImprovisedSoundOnlyTake(
          kind: OcptTakeKind.soundOnly,
          id: id,
          shotId: null,
          takeNumber: 1,
        ),
        isTrue,
      );
    });
  });

  group('ocptProposeSoundOnlyAttachments', () {
    OcptSoundOnlyAttachments propose(
      OcptSoundOnlyKind kind, {
      OcptSoundOnlyLastTake? lastTake,
      String? slotSetId = 'set-1',
      String? slotLocationId = 'location-1',
    }) => ocptProposeSoundOnlyAttachments(
      kind: kind,
      currentShotId: 'shot-1',
      currentSceneId: 'scene-1',
      lastTake: lastTake,
      slotSetId: slotSetId,
      slotLocationId: slotLocationId,
    );

    test('lines go to the current shot', () {
      final proposal = propose(OcptSoundOnlyKind.wildLines);

      expect(proposal.shotId, 'shot-1');
      expect(proposal.relatedTakeId, isNull);
    });

    test('lines also go to the last take when it was no good for sound', () {
      final proposal = propose(
        OcptSoundOnlyKind.wildLines,
        lastTake: (id: 'take-9', shotId: 'shot-1', isFlawedForSound: true),
      );

      expect(proposal.relatedTakeId, 'take-9');
    });

    test('lines ignore a last take that was good, or of another shot', () {
      expect(
        propose(
          OcptSoundOnlyKind.wildLines,
          lastTake: (id: 'take-9', shotId: 'shot-1', isFlawedForSound: false),
        ).relatedTakeId,
        isNull,
      );
      expect(
        propose(
          OcptSoundOnlyKind.wildLines,
          lastTake: (id: 'take-9', shotId: 'shot-2', isFlawedForSound: true),
        ).relatedTakeId,
        isNull,
      );
    });

    test('an ambience goes to the set of the slot, else to its location', () {
      expect(propose(OcptSoundOnlyKind.ambience).setId, 'set-1');
      expect(propose(OcptSoundOnlyKind.roomTone).locationId, isNull);

      final withoutSet = propose(OcptSoundOnlyKind.ambience, slotSetId: null);

      expect(withoutSet.setId, isNull);
      expect(withoutSet.locationId, 'location-1');
      expect(withoutSet.sceneIds, isEmpty);
    });

    test('an effect goes to the current sequence', () {
      expect(propose(OcptSoundOnlyKind.effect).sceneIds, ['scene-1']);
    });
  });

  group('verdicts', () {
    test('only lines carry a verdict', () {
      expect(ocptSoundOnlyHasVerdict(OcptSoundOnlyKind.wildLines), isTrue);
      expect(ocptSoundOnlyHasVerdict(OcptSoundOnlyKind.ambience), isFalse);
      expect(ocptSoundOnlyHasVerdict(OcptSoundOnlyKind.roomTone), isFalse);
      expect(ocptSoundOnlyHasVerdict(OcptSoundOnlyKind.effect), isFalse);
      expect(ocptSoundOnlyHasVerdict(null), isFalse);
    });

    test('a take is flawed for sound as soon as one recorder says no good or partly good', () {
      expect(ocptIsFlawedForSound([OcptTakeVerdict.good, OcptTakeVerdict.partial]), isTrue);
      expect(ocptIsFlawedForSound([OcptTakeVerdict.partial]), isTrue);
      expect(ocptIsFlawedForSound([OcptTakeVerdict.good, OcptTakeVerdict.noGood]), isTrue);
      expect(ocptIsFlawedForSound([OcptTakeVerdict.good, OcptTakeVerdict.undecided]), isFalse);
      expect(ocptIsFlawedForSound(const []), isFalse);
    });
  });

  test('the improvised label carries the day tag', () {
    expect(
      ocptImprovisedSoundOnlyLabel(dayTag: 'J2', soundOnlyWord: 'Son seul', takeNumber: 1),
      'J2 · Son seul 1',
    );
  });

  group('ocptSoundOnlySlatePrefix', () {
    test('keeps the prefix of the last number, and leaves the rest to type', () {
      expect(ocptSoundOnlySlatePrefix('2-3-T04'), '2-3-');
      expect(ocptSoundOnlySlatePrefix('ZOOM0012'), isEmpty);
      expect(ocptSoundOnlySlatePrefix(null), isEmpty);
    });
  });
}
