// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';

/// What the text reader of the on-set mode has to say about the shot it is opened on.
enum OcptOnSetScriptState {
  /// The shot is attached to a passage of its sequence: the reader marks it.
  passage,

  /// The shot has no passage of the script: the reader opens on the start of its sequence.
  noCoverage,

  /// The sequence of the shot is gone from the screenplay: the reader opens at the top.
  sequenceDeleted,

  /// The episode holds no sequence at all.
  emptyEpisode,
}

/// One line-sized element of the text reader, in reading order.
sealed class OcptOnSetScriptItem extends Equatable {
  /// The position, in [OcptOnSetScript.sequences], of the sequence this item belongs to.
  final int sequenceIndex;

  /// Class constructor
  const OcptOnSetScriptItem({required this.sequenceIndex});
}

/// The heading line of a sequence: `3 · EXT. GARE – PARVIS – JOUR`.
class OcptOnSetScriptHeadingItem extends OcptOnSetScriptItem {
  /// The words of the heading, the number of the sequence first.
  final String label;

  /// Class constructor
  const OcptOnSetScriptHeadingItem({required super.sequenceIndex, required this.label});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sequenceIndex, label];
}

/// A block of the screenplay of a sequence, as the reader sets it.
class OcptOnSetScriptBlockItem extends OcptOnSetScriptItem {
  /// The block laid out from the source line.
  final OcptScriptWordBlock block;

  /// The printed text of the block, the Fountain markers resolved away and the case applied, which
  /// is what decides how many lines it wraps to.
  final String printed;

  /// Whether the block belongs to the passage of the shot shown.
  final bool isPassage;

  /// Whether the block is the first of the passage of the shot shown.
  final bool isPassageStart;

  /// Get how many columns the block is indented by, from the left edge of the text.
  int get indentColumns => _ocptOnSetScriptIndentColumnsOf(block.type);

  /// Class constructor
  const OcptOnSetScriptBlockItem({
    required super.sequenceIndex,
    required this.block,
    required this.printed,
    required this.isPassage,
    required this.isPassageStart,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sequenceIndex, block, printed, isPassage, isPassageStart];
}

/// Get the columns a line of [type] is set in from the left edge of the text: half of what the
/// screenplay page sets it in from its action, which keeps names, parentheticals, speeches and
/// lyrics apart in the same order on a narrow screen. Every other line starts at the edge.
int _ocptOnSetScriptIndentColumnsOf(FountainLineType type) {
  final metrics = FountainLayoutMetrics.usLetter();

  return switch (type) {
    FountainLineType.character ||
    FountainLineType.parenthetical ||
    FountainLineType.dialogue ||
    FountainLineType.lyrics =>
      (metrics.elementOf(type).leftIndentColumns - metrics.action.leftIndentColumns) ~/ 2,
    _ => 0,
  };
}

/// A sequence of the episode, as the reader lists it.
class OcptOnSetScriptSequence extends Equatable {
  /// The id of the scene the sequence is.
  final String sceneId;

  /// The words of its heading: the number first, then the heading in capitals.
  final String heading;

  /// Class constructor
  const OcptOnSetScriptSequence({required this.sceneId, required this.heading});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sceneId, heading];
}

/// The text of a whole episode, recomposed for the text reader, and where the passage of the shot
/// shown sits in it.
///
/// Every sequence is a heading item followed by its blocks; the heading line of the screenplay
/// itself is not repeated, since the reader's own heading stands for it.
class OcptOnSetScript extends Equatable {
  /// The empty script of an episode with no sequence.
  static const empty = OcptOnSetScript(
    sequences: [],
    items: [],
    state: OcptOnSetScriptState.emptyEpisode,
    passageItemIndex: null,
    openingItemIndex: 0,
    shotRank: null,
    shotCount: 0,
  );

  /// The sequences of the episode, in screenplay order.
  final List<OcptOnSetScriptSequence> sequences;

  /// Every element of the episode, in reading order.
  final List<OcptOnSetScriptItem> items;

  /// What the reader can say about the shot shown.
  final OcptOnSetScriptState state;

  /// The position in [items] of the first block of the passage, or null when there is none.
  final int? passageItemIndex;

  /// The position in [items] the reader opens at: the start of the passage, the heading of the
  /// sequence of a shot with no passage, or the top.
  final int openingItemIndex;

  /// The rank of the shot shown among the image shots of its sequence, counted from 1, or null for
  /// a shot the reader does not number (a sound-only take, a shot with no sequence).
  final int? shotRank;

  /// How many image shots the sequence of the shot shown holds, or 0 when it has none.
  final int shotCount;

  /// Get the position in [items] of the last block of the passage, or null when there is none.
  int? get passageEndItemIndex {
    final start = passageItemIndex;
    if (start == null) {
      return null;
    }

    var end = start;
    for (var index = start; index < items.length; index++) {
      final item = items[index];
      if (item is OcptOnSetScriptBlockItem && item.isPassage) {
        end = index;
      }
    }

    return end;
  }

  /// Class constructor
  const OcptOnSetScript({
    required this.sequences,
    required this.items,
    required this.state,
    required this.passageItemIndex,
    required this.openingItemIndex,
    required this.shotRank,
    required this.shotCount,
  });

  /// Get the position in [items] of the heading of the sequence at [sequenceIndex], or null.
  int? headingItemIndexOf(int sequenceIndex) {
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      if (item is OcptOnSetScriptHeadingItem && item.sequenceIndex == sequenceIndex) {
        return index;
      }
    }

    return null;
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    sequences,
    items,
    state,
    passageItemIndex,
    openingItemIndex,
    shotRank,
    shotCount,
  ];
}

/// Recompose the episode whose shot list is [shotList] and whose Fountain text is [fountainText],
/// marking the passage of [shot].
///
/// A block belongs to the passage when one of the shot's coverage ranges overlaps it; the shot's
/// ranges on other sequences mark those sequences too, since a shot may cover several. A shot with
/// no range, or a sound-only take, has no passage and the reader opens on the start of its
/// sequence; a shot whose sequence is gone from the screenplay opens at the top. [shot] may be
/// null (nothing is shown yet): the reader then opens at the top.
///
/// [printedOf] answers the printed text of a block, the Fountain markers resolved away and the case
/// applied: the rule leaves it to the caller since that depends on the screen's own display
/// helpers.
OcptOnSetScript ocptOnSetScriptOf({
  required OcptShotListSnapshot shotList,
  required String fountainText,
  required OcptShot? shot,
  required String Function(OcptScriptWordBlock block) printedOf,
}) {
  final scenes = [
    for (final sequence in shotList.sequences)
      if (sequence is OcptSceneShotSequence) sequence,
  ];
  if (scenes.isEmpty) {
    return OcptOnSetScript.empty;
  }

  final ranges = shot?.coverageRanges ?? const [];
  final items = <OcptOnSetScriptItem>[];
  final sequences = <OcptOnSetScriptSequence>[];
  int? passageIndex;
  for (var index = 0; index < scenes.length; index++) {
    final scene = scenes[index];
    final end = scene.charEnd.clamp(0, fountainText.length);
    final start = scene.charStart.clamp(0, end);
    final layout = OcptScriptWordLayout.of(
      sceneId: scene.sceneId,
      sceneText: fountainText.substring(start, end),
    );
    final heading = "${scene.displaySceneNumber} · ${scene.heading.toUpperCase()}";
    sequences.add(OcptOnSetScriptSequence(sceneId: scene.sceneId, heading: heading));
    items.add(OcptOnSetScriptHeadingItem(sequenceIndex: index, label: heading));

    var isFirstOfPassage = true;
    for (final block in layout.blocks) {
      if (_ocptOnSetScriptSkips(block.type)) {
        continue;
      }

      final printed = printedOf(block);
      if (printed.isEmpty) {
        continue;
      }

      final isPassage = layout.rangesIn(block, ranges).isNotEmpty;
      final isStart = isPassage && isFirstOfPassage;
      if (isStart) {
        isFirstOfPassage = false;
        passageIndex ??= items.length;
      }

      items.add(
        OcptOnSetScriptBlockItem(
          sequenceIndex: index,
          block: block,
          printed: printed,
          isPassage: isPassage,
          isPassageStart: isStart,
        ),
      );
    }
  }

  final sceneIndex = shot?.sceneId == null
      ? -1
      : scenes.indexWhere((scene) => scene.sceneId == shot!.sceneId);
  final sequence = sceneIndex < 0 ? null : scenes[sceneIndex];
  final images = sequence?.imageShots ?? const <OcptShot>[];
  final rankIndex = shot == null ? -1 : images.indexWhere((candidate) => candidate.id == shot.id);

  final OcptOnSetScriptState state;
  final int opening;
  if (passageIndex != null) {
    state = OcptOnSetScriptState.passage;
    opening = passageIndex;
  } else if (sequence == null) {
    state = shot == null ? OcptOnSetScriptState.noCoverage : OcptOnSetScriptState.sequenceDeleted;
    opening = 0;
  } else {
    state = OcptOnSetScriptState.noCoverage;
    opening = _ocptOnSetScriptHeadingIndex(items, sceneIndex);
  }

  return OcptOnSetScript(
    sequences: sequences,
    items: items,
    state: state,
    passageItemIndex: passageIndex,
    openingItemIndex: opening,
    shotRank: rankIndex < 0 ? null : rankIndex + 1,
    shotCount: images.length,
  );
}

/// Get the position of the heading item of the sequence [sequenceIndex] in [items].
int _ocptOnSetScriptHeadingIndex(List<OcptOnSetScriptItem> items, int sequenceIndex) {
  for (var index = 0; index < items.length; index++) {
    final item = items[index];
    if (item is OcptOnSetScriptHeadingItem && item.sequenceIndex == sequenceIndex) {
      return index;
    }
  }

  return 0;
}

/// Tell whether the reader leaves a block of [type] out: the heading, which the reader's own
/// heading line replaces, and what a screenplay never prints.
bool _ocptOnSetScriptSkips(FountainLineType type) =>
    type == FountainLineType.sceneHeading ||
    type == FountainLineType.section ||
    type == FountainLineType.synopsis ||
    type == FountainLineType.pageBreak;

/// How tall the elements of the text reader are, and where each one starts: the geometry that
/// lets a lazy list know the offset of any item without laying the others out.
///
/// The font is fixed-pitch, so how many lines a block wraps to depends on the width of the text in
/// columns only.
class OcptOnSetScriptGeometry extends Equatable {
  /// The height of each item, in order.
  final List<double> heights;

  /// The offset at which each item starts, in order.
  final List<double> offsets;

  /// The height of the whole text.
  final double totalHeight;

  /// Class constructor
  const OcptOnSetScriptGeometry._({
    required this.heights,
    required this.offsets,
    required this.totalHeight,
  });

  /// Compute the geometry of [script] for a text [columns] wide, whose line is [lineHeight] high,
  /// with [blockGap] left under each block, a heading line [headingHeight] high, and
  /// [startLabelHeight] more over the block that starts the passage, for its label.
  factory OcptOnSetScriptGeometry.of({
    required OcptOnSetScript script,
    required int columns,
    required double lineHeight,
    required double blockGap,
    required double headingHeight,
    double startLabelHeight = 0,
  }) {
    final heights = <double>[];
    final offsets = <double>[];
    var offset = 0.0;
    for (final item in script.items) {
      final height = switch (item) {
        OcptOnSetScriptHeadingItem() => headingHeight,
        final OcptOnSetScriptBlockItem block =>
          ocptOnSetScriptLineCount(block.printed, columns - block.indentColumns) * lineHeight +
              blockGap +
              (block.isPassageStart ? startLabelHeight : 0),
      };
      offsets.add(offset);
      heights.add(height);
      offset += height;
    }

    return OcptOnSetScriptGeometry._(heights: heights, offsets: offsets, totalHeight: offset);
  }

  /// Get the offset of the item at [index], or 0 when there is none.
  double offsetOf(int index) => index >= 0 && index < offsets.length ? offsets[index] : 0;

  /// Get the height of the item at [index], or 0 when there is none.
  double heightOf(int index) => index >= 0 && index < heights.length ? heights[index] : 0;

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [heights, offsets, totalHeight];
}

/// Get how many lines [text] wraps to in a column [columns] wide, breaking at spaces and cutting a
/// word longer than the column; a text with nothing in it is one line.
int ocptOnSetScriptLineCount(String text, int columns) {
  final width = columns < 1 ? 1 : columns;
  var lines = 0;
  for (final paragraph in text.split("\n")) {
    lines += _ocptOnSetScriptParagraphLines(paragraph, width);
  }

  return lines < 1 ? 1 : lines;
}

/// Get how many lines the single line of text [paragraph] wraps to in [width] columns.
int _ocptOnSetScriptParagraphLines(String paragraph, int width) {
  var lines = 1;
  var used = 0;
  for (final word in paragraph.split(" ")) {
    var remaining = word.length;
    if (used > 0 && used + 1 + remaining <= width) {
      used += 1 + remaining;
      continue;
    }

    if (used > 0) {
      lines++;
      used = 0;
    }

    while (remaining > width) {
      lines++;
      remaining -= width;
    }
    used = remaining;
  }

  return lines;
}
