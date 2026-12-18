// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// One phrase of the seeded vocabulary of the notes of a take: its stored key and its family.
///
/// The words of a phrase are not here: the key is what is stored, and each device words it in its
/// own language.
class OcptTakeTagPhrase extends Equatable {
  /// The key stored in `take_tags.phraseKey`.
  final String key;

  /// The family the phrase is listed under.
  final OcptTakeTagFamily family;

  /// Class constructor
  const OcptTakeTagPhrase(this.key, this.family);

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptTakeTagPhrase($key, ${family.name})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [key, family];
}

/// The key of the phrase "False start", one of the two tags always offered first.
const ocptFalseStartPhraseKey = 'falseStart';

/// The key of the phrase "Incomplete", one of the two tags always offered first.
const ocptIncompletePhraseKey = 'incomplete';

/// The seeded vocabulary of the notes of a take, family by family, in the order the notes sheet
/// lists them and a tie between two equally used tags is settled by.
const ocptTakeTagPhrases = <OcptTakeTagPhrase>[
  OcptTakeTagPhrase('blur', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('lateFocus', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('boomInFrame', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('boomShadow', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('colourCast', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('framing', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('lateMove', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('reflection', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('objectInFrame', OcptTakeTagFamily.image),
  OcptTakeTagPhrase('boomNoise', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('plane', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('straySound', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('overlap', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('micRustle', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('offMic', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('wildTrackNeeded', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('radioInterference', OcptTakeTagFamily.sound),
  OcptTakeTagPhrase('greatPerformance', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('flubbedLine', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('giggles', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('pace', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('energy', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('missedMark', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('voiceLevel', OcptTakeTagFamily.acting),
  OcptTakeTagPhrase('textChanged', OcptTakeTagFamily.dialogue),
  OcptTakeTagPhrase('lineForgotten', OcptTakeTagFamily.dialogue),
  OcptTakeTagPhrase('addedLine', OcptTakeTagFamily.dialogue),
  OcptTakeTagPhrase('adLib', OcptTakeTagFamily.dialogue),
  OcptTakeTagPhrase('textError', OcptTakeTagFamily.dialogue),
  OcptTakeTagPhrase('continuityError', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('eyeline', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('lookAtCamera', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('crossedAxis', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('gestureOnLine', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('prop', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase('costume', OcptTakeTagFamily.continuity),
  OcptTakeTagPhrase(ocptFalseStartPhraseKey, OcptTakeTagFamily.form),
  OcptTakeTagPhrase(ocptIncompletePhraseKey, OcptTakeTagFamily.form),
  OcptTakeTagPhrase('retakeWithinTake', OcptTakeTagFamily.form),
  OcptTakeTagPhrase('endSlate', OcptTakeTagFamily.form),
  OcptTakeTagPhrase('series', OcptTakeTagFamily.form),
  OcptTakeTagPhrase('noSlate', OcptTakeTagFamily.form),
  OcptTakeTagPhrase('preferred', OcptTakeTagFamily.directing),
  OcptTakeTagPhrase('goodForStart', OcptTakeTagFamily.directing),
  OcptTakeTagPhrase('goodUntil', OcptTakeTagFamily.directing),
  OcptTakeTagPhrase('reserve', OcptTakeTagFamily.directing),
];

/// Get the seeded phrases of [family], in vocabulary order.
List<OcptTakeTagPhrase> ocptTakeTagPhrasesOf(OcptTakeTagFamily family) => [
  for (final phrase in ocptTakeTagPhrases)
    if (phrase.family == family) phrase,
];

/// Get the seeded phrase stored under [key], or null for a key this build does not know (a tag
/// written by a later one).
OcptTakeTagPhrase? ocptTakeTagPhraseOf(String key) {
  for (final phrase in ocptTakeTagPhrases) {
    if (phrase.key == key) {
      return phrase;
    }
  }

  return null;
}

/// What a tag says, before it is put on a take: a seeded phrase (by its key) or a typed text.
class OcptTakeTagChoice extends Equatable {
  /// The key of the seeded phrase, or the empty text for a typed tag.
  final String phraseKey;

  /// The text of a typed tag, or the empty text for a seeded phrase.
  final String label;

  /// The family the tag belongs to.
  final OcptTakeTagFamily family;

  /// Tell whether the tag is a seeded phrase.
  bool get isPhrase => phraseKey.isNotEmpty;

  /// Get the key two tags of the same meaning share: the phrase key, or the typed text trimmed and
  /// lower-cased. The two kinds never meet.
  String get key => ocptTakeTagKey(phraseKey: phraseKey, label: label);

  /// Class constructor
  const OcptTakeTagChoice({required this.phraseKey, required this.label, required this.family});

  /// Build the choice of the seeded phrase [phrase].
  OcptTakeTagChoice.phrase(OcptTakeTagPhrase phrase)
    : phraseKey = phrase.key,
      label = '',
      family = phrase.family;

  /// Build the choice of a tag typed as [text], which belongs to no family but the last one.
  OcptTakeTagChoice.typed(String text)
    : phraseKey = '',
      label = text.trim(),
      family = OcptTakeTagFamily.other;

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptTakeTagChoice($key)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [key, family];
}

/// Get the key that stands for a tag: `phrase:<key>` for a seeded phrase, `text:<text>` for a typed
/// one, the text being trimmed and lower-cased so that "Perche " and "perche" are one tag.
///
/// The prefix keeps a typed text from ever meeting the key of a seeded phrase.
String ocptTakeTagKey({required String phraseKey, required String label}) =>
    phraseKey.isNotEmpty ? 'phrase:$phraseKey' : 'text:${label.trim().toLowerCase()}';

/// Get the deterministic id of the tag of [key] ([ocptTakeTagKey]) on the take [takeId], naming
/// the character [roleId], the camera [deviceId] and the microphone [inputId] when it does.
///
/// Two devices that put the same tag on the same take write the same row.
String ocptTakeTagId({
  required String takeId,
  required String key,
  String? roleId,
  String? deviceId,
  String? inputId,
}) => ocptDeterministicLinkId(
  tableName: 'take_tags',
  parentIds: [takeId, key, roleId ?? '', deviceId ?? '', inputId ?? ''],
);
