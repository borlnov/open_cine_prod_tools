// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';

/// How many earlier texts the field of a continuity note proposes at most.
const ocptOnSetNoteProposalCount = 3;

/// Get the earlier texts of the project's continuity notes that a typed [query] proposes, the most
/// probable first.
///
/// A text is proposed when a **word** of it starts with what is typed, the case and the accents not
/// counting; a query of several words matches where its first word starts a word and the rest
/// follows as written. A text whose whole start is the query comes first, then the most written in
/// the project, then the most recent. A text already typed in full is not proposed back, and the
/// same text written twice is proposed once, as it was last written. An empty query proposes
/// nothing.
///
/// [liveNotes] are the live notes of the project, whatever they are about: the vocabulary is
/// learned from what the crew wrote, and nothing more is stored for it.
List<String> ocptSearchOnSetNoteTexts({
  required String query,
  required Iterable<OcptOnSetNote> liveNotes,
  int count = ocptOnSetNoteProposalCount,
}) {
  final needle = ocptResourcesSearchNormalized(query);
  if (needle.isEmpty) {
    return const [];
  }

  final counts = <String, int>{};
  final latest = <String, OcptOnSetNote>{};
  for (final note in liveNotes) {
    final key = ocptResourcesSearchNormalized(note.body);
    if (key.isEmpty) {
      continue;
    }

    counts.update(key, (known) => known + 1, ifAbsent: () => 1);
    final known = latest[key];
    if (known == null || note.createdAt.isAfter(known.createdAt)) {
      latest[key] = note;
    }
  }

  final matches = [
    for (final entry in latest.entries)
      if (entry.key != needle && ocptResourcesSearchHasWordStartingWith(entry.key, needle)) entry,
  ];
  matches.sort((a, b) {
    final aPrefix = a.key.startsWith(needle) ? 0 : 1;
    final bPrefix = b.key.startsWith(needle) ? 0 : 1;
    if (aPrefix != bPrefix) {
      return aPrefix.compareTo(bPrefix);
    }

    final byCount = counts[b.key]!.compareTo(counts[a.key]!);
    if (byCount != 0) {
      return byCount;
    }

    final byTime = b.value.createdAt.compareTo(a.value.createdAt);

    return byTime != 0 ? byTime : a.key.compareTo(b.key);
  });

  return [for (final match in matches.take(count)) match.value.body];
}
