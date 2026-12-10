// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';

/// How many chips the notes sheet offers before anything is typed.
const ocptMostUsedTakeTagCount = 6;

/// How many lines the proposals of a typed text take at most, the line that creates the typed text
/// included.
const ocptTakeTagProposalCount = 4;

/// How many of the most placed tags, and of the most recently placed ones, follow the two tags
/// always offered first.
const _ocptTagsPerCriterion = 2;

/// Get the chips offered before anything is typed: **"False start" and "Incomplete" first, then the
/// two tags most placed in the project, then the two placed most recently**.
///
/// [liveTags] are the live tags of the project, whatever their take. The most placed are counted
/// by key, a tie being settled by the order of the vocabulary (a typed tag coming after every
/// seeded phrase, in the alphabetical order of its key). The most recent are distinct keys by
/// [OcptTakeTag.createdAt], the latest first. A tag already shown is never repeated, the two
/// fixed ones included, and the place a repeat frees is taken by the next tag in the order of
/// frequency, so that when the two most recent are the two most placed, the four are the four most
/// placed. A project with too few tags fills the rest from the vocabulary, in its order.
List<OcptTakeTagChoice> ocptMostUsedTakeTags(
  Iterable<OcptTakeTag> liveTags, {
  int count = ocptMostUsedTakeTagCount,
}) {
  final fixed = [
    for (final key in [ocptFalseStartPhraseKey, ocptIncompletePhraseKey])
      OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!),
  ];
  final shown = <String>{for (final choice in fixed) choice.key};
  final result = [...fixed];

  final byFrequency = _rankByFrequency(liveTags);
  var frequencyCursor = 0;

  // Add the next tag of the frequency order that is not shown yet, if any is left.
  void addNextMostPlaced() {
    while (frequencyCursor < byFrequency.length) {
      final choice = byFrequency[frequencyCursor++];
      if (shown.add(choice.key)) {
        result.add(choice);
        return;
      }
    }
  }

  for (var index = 0; index < _ocptTagsPerCriterion; index++) {
    addNextMostPlaced();
  }

  final choicesByKey = {for (final choice in byFrequency) choice.key: choice};
  for (final key in _mostRecentKeys(liveTags, _ocptTagsPerCriterion)) {
    final choice = choicesByKey[key];
    if (choice != null && shown.add(key)) {
      result.add(choice);
    } else {
      addNextMostPlaced();
    }
  }

  for (final phrase in ocptTakeTagPhrases) {
    if (result.length >= count) {
      break;
    }

    final choice = OcptTakeTagChoice.phrase(phrase);
    if (shown.add(choice.key)) {
      result.add(choice);
    }
  }

  return result.take(count).toList();
}

/// Get the tags a typed [query] proposes, the most probable first.
///
/// Every seeded phrase one of whose **words** starts with what is typed (in any family) is
/// proposed, and so is every tag already typed in the project, matched the same way; the case and
/// the accents do not count. [phraseLabel] words a seeded phrase in the language of the device. A
/// phrase whose whole text starts with the query comes first, then the most placed in the project,
/// then the order of the vocabulary. An empty query proposes nothing.
List<OcptTakeTagChoice> ocptSearchTakeTags({
  required String query,
  required String Function(String phraseKey) phraseLabel,
  required Iterable<OcptTakeTag> liveTags,
}) {
  final needle = ocptResourcesSearchNormalized(query);
  if (needle.isEmpty) {
    return const [];
  }

  final ranked = _rankByFrequency(liveTags);
  final counts = _countsOf(liveTags);
  final candidates = <(OcptTakeTagChoice, String)>[
    for (final phrase in ocptTakeTagPhrases)
      (OcptTakeTagChoice.phrase(phrase), phraseLabel(phrase.key)),
    for (final choice in ranked)
      if (!choice.isPhrase) (choice, choice.label),
  ];
  final matches = <(OcptTakeTagChoice, String, int)>[];
  var order = 0;
  for (final (choice, text) in candidates) {
    final normalised = ocptResourcesSearchNormalized(text);
    if (_hasWordStartingWith(normalised, needle)) {
      matches.add((choice, normalised, order));
    }
    order++;
  }

  matches.sort((a, b) {
    final aPrefix = a.$2.startsWith(needle) ? 0 : 1;
    final bPrefix = b.$2.startsWith(needle) ? 0 : 1;
    if (aPrefix != bPrefix) {
      return aPrefix.compareTo(bPrefix);
    }

    final byCount = (counts[b.$1.key] ?? 0).compareTo(counts[a.$1.key] ?? 0);

    return byCount != 0 ? byCount : a.$3.compareTo(b.$3);
  });

  return [for (final match in matches) match.$1];
}

/// Tell whether a word of [text] starts with [needle], both normalised. A needle holding several
/// words matches where its first word starts a word and the rest follows as written.
bool _hasWordStartingWith(String text, String needle) {
  var from = 0;
  while (true) {
    final index = text.indexOf(needle, from);
    if (index < 0) {
      return false;
    }
    if (index == 0 || text[index - 1] == ' ' || text[index - 1] == "'") {
      return true;
    }

    from = index + 1;
  }
}

/// Count the live tags by key.
Map<String, int> _countsOf(Iterable<OcptTakeTag> liveTags) {
  final counts = <String, int>{};
  for (final tag in liveTags) {
    counts.update(tag.key, (count) => count + 1, ifAbsent: () => 1);
  }

  return counts;
}

/// Rank the distinct tags of [liveTags] from the most placed to the least, a tie going to the
/// vocabulary order and then, for typed tags, to the alphabetical order of their key.
List<OcptTakeTagChoice> _rankByFrequency(Iterable<OcptTakeTag> liveTags) {
  final counts = _countsOf(liveTags);
  final choices = <String, OcptTakeTagChoice>{};
  for (final tag in liveTags) {
    choices.putIfAbsent(tag.key, () => tag.choice);
  }

  final vocabularyRank = {
    for (var index = 0; index < ocptTakeTagPhrases.length; index++)
      'phrase:${ocptTakeTagPhrases[index].key}': index,
  };
  int rankOf(String key) => vocabularyRank[key] ?? ocptTakeTagPhrases.length;

  final keys = choices.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      if (byCount != 0) {
        return byCount;
      }

      final byRank = rankOf(a).compareTo(rankOf(b));

      return byRank != 0 ? byRank : a.compareTo(b);
    });

  return [for (final key in keys) choices[key]!];
}

/// Get the [count] distinct keys of the tags placed most recently, the latest first.
List<String> _mostRecentKeys(Iterable<OcptTakeTag> liveTags, int count) {
  final latest = <String, DateTime>{};
  for (final tag in liveTags) {
    final known = latest[tag.key];
    if (known == null || tag.createdAt.isAfter(known)) {
      latest[tag.key] = tag.createdAt;
    }
  }

  final keys = latest.keys.toList()
    ..sort((a, b) {
      final byTime = latest[b]!.compareTo(latest[a]!);

      return byTime != 0 ? byTime : a.compareTo(b);
    });

  return keys.take(count).toList();
}
