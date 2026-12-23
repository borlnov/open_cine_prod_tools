// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_suggestions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// The words of the phrases the search tests use, in English.
const _words = {
  'boomInFrame': 'Boom in frame',
  'boomShadow': 'Boom shadow',
  'boomNoise': 'Boom noise',
  'blur': 'Blur',
  'energy': 'Énergie',
  'plane': 'Plane',
};

/// Get the words of the phrase [key] in the tests.
String _label(String key) => _words[key] ?? key;

/// Build a tag of the phrase [key] (or the typed text [text]) put on a take at [minute].
OcptTakeTag _tag(String? key, int minute, {String? text, String takeId = 'take-1'}) {
  final choice = key != null
      ? OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!)
      : OcptTakeTagChoice.typed(text!);

  return OcptTakeTag(
    id: 'tag-$takeId-${choice.key}-$minute',
    takeId: takeId,
    phraseKey: choice.phraseKey,
    label: choice.label,
    family: choice.family,
    roleId: null,
    deviceId: null,
    inputId: null,
    createdAt: DateTime.utc(2026, 12, 10, 9, minute),
    sortKey: 'a$minute',
  );
}

/// Get the keys of [choices].
List<String> _keys(List<OcptTakeTagChoice> choices) => [for (final c in choices) c.key];

/// Run the tests of the notes suggestions.
void main() {
  group('ocptMostUsedTakeTags', () {
    test('an empty project offers the two forms, then the vocabulary in order', () {
      final chips = ocptMostUsedTakeTags(const []);

      expect(_keys(chips), [
        'phrase:falseStart',
        'phrase:incomplete',
        'phrase:blur',
        'phrase:lateFocus',
        'phrase:boomInFrame',
        'phrase:boomShadow',
      ]);
    });

    test('puts the two most placed, then the two most recent', () {
      final tags = [
        for (var index = 0; index < 3; index++) _tag('boomNoise', index),
        for (var index = 3; index < 5; index++) _tag('plane', index),
        _tag('energy', 5),
        _tag('blur', 6),
        _tag('giggles', 7),
      ];

      expect(_keys(ocptMostUsedTakeTags(tags)), [
        'phrase:falseStart',
        'phrase:incomplete',
        'phrase:boomNoise',
        'phrase:plane',
        'phrase:giggles',
        'phrase:blur',
      ]);
    });

    test('a tie of frequency goes to the vocabulary order, a typed tag coming last', () {
      final tags = [_tag(null, 1, text: 'dog'), _tag('plane', 2), _tag('blur', 3)];

      expect(_keys(ocptMostUsedTakeTags(tags)).sublist(2, 4), ['phrase:blur', 'phrase:plane']);
    });

    test('a tag shown is never repeated: the freed place takes the next most placed', () {
      // The two most recent (plane, boomNoise) are the two most placed: the four are the four
      // most placed.
      final tags = [
        _tag('boomNoise', 0),
        _tag('boomNoise', 1),
        _tag('plane', 2),
        _tag('plane', 3),
        _tag('plane', 4),
        _tag('blur', 5),
        _tag('energy', 6),
        _tag('energy', 7),
        _tag('plane', 8),
        _tag('boomNoise', 9),
      ];

      expect(_keys(ocptMostUsedTakeTags(tags)), [
        'phrase:falseStart',
        'phrase:incomplete',
        'phrase:plane',
        'phrase:boomNoise',
        'phrase:energy',
        'phrase:blur',
      ]);
    });

    test('a fixed tag among the most recent frees its place too', () {
      final tags = [
        _tag('plane', 0),
        _tag('plane', 1),
        _tag('blur', 2),
        _tag('energy', 3),
        _tag('falseStart', 4),
      ];

      final chips = _keys(ocptMostUsedTakeTags(tags));

      expect(chips.sublist(0, 4), [
        'phrase:falseStart',
        'phrase:incomplete',
        'phrase:plane',
        'phrase:blur',
      ]);
      expect(chips.toSet(), hasLength(6));
    });

    test('counts a typed tag by its trimmed, lower-cased text', () {
      final tags = [_tag(null, 1, text: 'Dog '), _tag(null, 2, text: 'dog'), _tag('plane', 3)];

      expect(_keys(ocptMostUsedTakeTags(tags)).sublist(2, 4), ['text:dog', 'phrase:plane']);
    });
  });

  group('ocptSearchTakeTags', () {
    List<String> search(String query, {List<OcptTakeTag> tags = const []}) =>
        _keys(ocptSearchTakeTags(query: query, phraseLabel: _label, liveTags: tags));

    test('proposes every phrase one of whose words starts with the text, in any family', () {
      expect(search('boo'), ['phrase:boomInFrame', 'phrase:boomShadow', 'phrase:boomNoise']);
    });

    test('puts a phrase that starts with the text before one that holds it in a later word', () {
      expect(search('sha').first, 'phrase:boomShadow');
      expect(search('noi'), ['phrase:boomNoise']);
    });

    test('does not match in the middle of a word', () {
      expect(search('oom'), isEmpty);
    });

    test('ignores the case and the accents', () {
      expect(search('ENERGIE'), ['phrase:energy']);
      expect(search('énerg'), ['phrase:energy']);
    });

    test('proposes the tags typed in the project, matched the same way', () {
      final tags = [_tag(null, 1, text: 'Boom cable'), _tag(null, 2, text: 'dog')];

      expect(search('cab', tags: tags), ['text:boom cable']);
      expect(search('boo', tags: tags), contains('text:boom cable'));
    });

    test('puts the most placed first among phrases that start the same way', () {
      final tags = [_tag('boomShadow', 1), _tag('boomShadow', 2), _tag('boomNoise', 3)];

      expect(search('boom', tags: tags), [
        'phrase:boomShadow',
        'phrase:boomNoise',
        'phrase:boomInFrame',
      ]);
    });

    test('an empty text proposes nothing', () {
      expect(search(''), isEmpty);
      expect(search('  '), isEmpty);
    });
  });

  group('the vocabulary', () {
    test('holds every family but the last, and forms are ordinary tags', () {
      final families = {for (final phrase in ocptTakeTagPhrases) phrase.family};

      expect(
        families,
        OcptTakeTagFamily.values.where((family) => family != OcptTakeTagFamily.other).toSet(),
      );
      expect(ocptTakeTagPhraseOf(ocptFalseStartPhraseKey)!.family, OcptTakeTagFamily.form);
      expect(ocptTakeTagPhraseOf(ocptIncompletePhraseKey)!.family, OcptTakeTagFamily.form);
      expect(ocptTakeTagPhrases.map((phrase) => phrase.key).toSet(), hasLength(46));
    });

    test('a tag id is the same for the same take, key and names, and differs otherwise', () {
      final id = ocptTakeTagId(takeId: 't', key: 'phrase:blur', deviceId: 'b');

      expect(id, ocptTakeTagId(takeId: 't', key: 'phrase:blur', deviceId: 'b'));
      expect(id, isNot(ocptTakeTagId(takeId: 't', key: 'phrase:blur')));
      expect(id, isNot(ocptTakeTagId(takeId: 'u', key: 'phrase:blur', deviceId: 'b')));
      expect(id, isNot(ocptTakeTagId(takeId: 't', key: 'phrase:blur', roleId: 'b')));
      expect(
        ocptTakeTagKey(phraseKey: '', label: ' Dog '),
        ocptTakeTagKey(phraseKey: '', label: 'dog'),
      );
      expect(
        ocptTakeTagKey(phraseKey: '', label: 'blur'),
        isNot(ocptTakeTagKey(phraseKey: 'blur', label: '')),
      );
    });
  });
}
