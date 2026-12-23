// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// Get the word of the family [family] of notes: `Image`, `Sound`, `Acting`, `Text`, `Continuity`,
/// `Form`, `Direction` or `Other`.
String ocptTakeTagFamilyLabel(Tr tr, OcptTakeTagFamily family) => switch (family) {
  OcptTakeTagFamily.image => tr.onSetTagFamilyImage,
  OcptTakeTagFamily.sound => tr.onSetTagFamilySound,
  OcptTakeTagFamily.acting => tr.onSetTagFamilyActing,
  OcptTakeTagFamily.dialogue => tr.onSetTagFamilyDialogue,
  OcptTakeTagFamily.continuity => tr.onSetTagFamilyContinuity,
  OcptTakeTagFamily.form => tr.onSetTagFamilyForm,
  OcptTakeTagFamily.directing => tr.onSetTagFamilyDirecting,
  OcptTakeTagFamily.other => tr.onSetTagFamilyOther,
};

/// Get the words of the seeded phrase stored under [key], or [key] itself for one this build does
/// not know (a phrase written by a later build).
String ocptTakeTagPhraseLabel(Tr tr, String key) => switch (key) {
  'blur' => tr.onSetTagPhraseBlur,
  'lateFocus' => tr.onSetTagPhraseLateFocus,
  'boomInFrame' => tr.onSetTagPhraseBoomInFrame,
  'boomShadow' => tr.onSetTagPhraseBoomShadow,
  'colourCast' => tr.onSetTagPhraseColourCast,
  'framing' => tr.onSetTagPhraseFraming,
  'lateMove' => tr.onSetTagPhraseLateMove,
  'reflection' => tr.onSetTagPhraseReflection,
  'objectInFrame' => tr.onSetTagPhraseObjectInFrame,
  'boomNoise' => tr.onSetTagPhraseBoomNoise,
  'plane' => tr.onSetTagPhrasePlane,
  'straySound' => tr.onSetTagPhraseStraySound,
  'overlap' => tr.onSetTagPhraseOverlap,
  'micRustle' => tr.onSetTagPhraseMicRustle,
  'offMic' => tr.onSetTagPhraseOffMic,
  'wildTrackNeeded' => tr.onSetTagPhraseWildTrackNeeded,
  'radioInterference' => tr.onSetTagPhraseRadioInterference,
  'greatPerformance' => tr.onSetTagPhraseGreatPerformance,
  'flubbedLine' => tr.onSetTagPhraseFlubbedLine,
  'giggles' => tr.onSetTagPhraseGiggles,
  'pace' => tr.onSetTagPhrasePace,
  'energy' => tr.onSetTagPhraseEnergy,
  'missedMark' => tr.onSetTagPhraseMissedMark,
  'voiceLevel' => tr.onSetTagPhraseVoiceLevel,
  'textChanged' => tr.onSetTagPhraseTextChanged,
  'lineForgotten' => tr.onSetTagPhraseLineForgotten,
  'addedLine' => tr.onSetTagPhraseAddedLine,
  'adLib' => tr.onSetTagPhraseAdLib,
  'textError' => tr.onSetTagPhraseTextError,
  'continuityError' => tr.onSetTagPhraseContinuityError,
  'eyeline' => tr.onSetTagPhraseEyeline,
  'lookAtCamera' => tr.onSetTagPhraseLookAtCamera,
  'crossedAxis' => tr.onSetTagPhraseCrossedAxis,
  'gestureOnLine' => tr.onSetTagPhraseGestureOnLine,
  'prop' => tr.onSetTagPhraseProp,
  'costume' => tr.onSetTagPhraseCostume,
  'falseStart' => tr.onSetTagPhraseFalseStart,
  'incomplete' => tr.onSetTagPhraseIncomplete,
  'retakeWithinTake' => tr.onSetTagPhraseRetakeWithinTake,
  'endSlate' => tr.onSetTagPhraseEndSlate,
  'series' => tr.onSetTagPhraseSeries,
  'noSlate' => tr.onSetTagPhraseNoSlate,
  'preferred' => tr.onSetTagPhrasePreferred,
  'goodForStart' => tr.onSetTagPhraseGoodForStart,
  'goodUntil' => tr.onSetTagPhraseGoodUntil,
  'reserve' => tr.onSetTagPhraseReserve,
  _ => key,
};

/// Get the words of the tag [choice], before it is put on a take: the phrase in the language of the
/// device, or the text typed.
String ocptTakeTagChoiceLabel(Tr tr, OcptTakeTagChoice choice) =>
    choice.isPhrase ? ocptTakeTagPhraseLabel(tr, choice.phraseKey) : choice.label;

/// Get the words of the tag [tag] as a take shows it: `Text changed · Marc`, `Blur · B`,
/// `Mic rustle · HF Marc`, or the phrase or the text alone when it names nobody. A character, a
/// camera or a microphone that is gone is left out.
String ocptTakeTagText(Tr tr, OcptTakeTag tag, OcptOnSetMedia media) {
  final base = ocptTakeTagChoiceLabel(tr, tag.choice);
  final name = tag.roleId != null
      ? media.wearerNameOf(tag.roleId)
      : tag.deviceId != null
      ? media.deviceOf(tag.deviceId!)?.label
      : media.inputLabelOf(tag.inputId);

  return name == null || name.isEmpty ? base : tr.onSetNotesWithName(base, name);
}
