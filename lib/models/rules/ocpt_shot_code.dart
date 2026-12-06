// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How a shot's own display code splits into the two halves every printed document reads it by.
///
/// A shot is coded `<sceneNumber>/<rank>` — `12/3` being the third shot of sequence 12 — and the
/// documents that print one never print the whole code: a call sheet's own `SEQ` and `PLANS`
/// columns, a shooting plan's sequence grid and its `Plan` column each name one half, the other
/// being already said by the row or the column they sit in. That split is stated **here**, in one
/// pure file both the manager layer's PDF services and `lib/models/`'s own pure layouts import: it
/// used to live in `ocpt_schedule_pdf_shared.dart`, which a `lib/models/` file may not depend on
/// (dependencies never reference their dependents), and the alternative — each side splitting the
/// code its own way — is exactly how two documents come to disagree about which shot they are
/// naming.
///
/// A code carrying no `/` at all is returned whole by both halves: it is a shot the app never
/// coded, and printing it verbatim says more than printing an empty cell.
///
/// **A sequence holds two series of rows**: the image shots, which the code above numbers
/// (`2/1`, `2/2`…), and the planned sound-only takes, which have a series of their own
/// ([ocptShotSeriesRanksOf]) and read `2 · Sound only 1` ([ocptShotCodeLabel]). The two ranks are
/// counted in the group's own `sortKey` order and never stored, so adding or moving a sound-only
/// take renumbers no image shot, and the other way round. [OcptShot.code] stays language-neutral
/// (`2/S1` for a sound-only take): the words of the label belong to the layer that has a `Tr`, and
/// are handed in.
library;

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';

/// Get the scene-number half of [shot]'s own `<sceneNumber>/<rank>` display code — what a call
/// sheet's
/// own `SEQ` column and a shooting plan's own sequence grid read a shot's scene off.
String ocptShotSceneNumberOf(OcptShot shot) =>
    shot.code.contains("/") ? shot.code.split("/").first : shot.code;

/// Get the per-scene rank half of [shot]'s own `<sceneNumber>/<rank>` display code — what a call
/// sheet's own `PLANS` column and a shooting plan's own `Plan`/sequence-grid cells read, since
/// whichever one is naming it already says the scene.
String ocptShotRankOf(OcptShot shot) =>
    shot.code.contains("/") ? shot.code.split("/").last : shot.code;

/// Get the 0-based rank each row of a sequence has **within its own series**, given whether each
/// row, in the group's `sortKey` order, is a planned sound-only take.
///
/// An image shot takes the next rank of the image shots and a sound-only take the next rank of the
/// sound-only takes, so `[false, true, false, true, true]` gives `[0, 0, 1, 1, 2]`: the second
/// image shot is `2/2` whether or not a sound-only take sits between it and the first. A rank is a
/// read of the current order, never a stored number, so two replicas that each add a take to the
/// same sequence cannot write the same number.
List<int> ocptShotSeriesRanksOf(List<bool> isSoundOnlyInOrder) {
  var imageCount = 0;
  var soundOnlyCount = 0;

  return [
    for (final isSoundOnly in isSoundOnlyInOrder)
      if (isSoundOnly) soundOnlyCount++ else imageCount++,
  ];
}

/// Get the code of [shot] as a person reads it: its `<scene>/<rank>` code for an image shot, and
/// `scene · soundOnlyWord rank` (`2 · Sound only 1`) for a planned sound-only take.
///
/// [soundOnlyWord] is the words naming a sound-only take, resolved by the caller from its `Tr`
/// (`Tr.shotListSoundOnlyCodeWord`): this rule is pure and holds no string of the interface.
String ocptShotCodeLabel(OcptShot shot, {required String soundOnlyWord}) => shot.isSoundOnly
    ? "${ocptShotSceneNumberOf(shot)} · $soundOnlyWord ${shot.position + 1}"
    : shot.code;

/// Get the label of a sound-only take read off its language-neutral [code] (`2/S1`), as
/// [ocptShotCodeLabel] writes it (`2 · Sound only 1`), or null while [code] is an image shot's.
///
/// For the places that hold a code alone, as a conflict's place does, with no [OcptShot] at hand.
String? ocptSoundOnlyCodeLabelOf(String code, {required String soundOnlyWord}) {
  final match = RegExp(r"^(.*)/S(\d+)$").firstMatch(code);

  return match == null ? null : "${match.group(1)} · $soundOnlyWord ${match.group(2)}";
}

/// Get what a call sheet's own `PLANS` column and a shooting plan's own cells print of [shot] once
/// the scene is said by the row they sit in: its rank for an image shot, and `soundOnlyWord rank`
/// (`Sound only 1`) for a planned sound-only take. See [ocptShotCodeLabel] for
/// [soundOnlyWord].
String ocptShotRankLabel(OcptShot shot, {required String soundOnlyWord}) =>
    shot.isSoundOnly ? "$soundOnlyWord ${shot.position + 1}" : ocptShotRankOf(shot);
