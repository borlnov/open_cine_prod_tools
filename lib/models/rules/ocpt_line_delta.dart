// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_diff.dart';

/// One change of a [OcptLineDelta]: [removed] lines of the text it applies to, starting at line
/// [start], were replaced by [added] lines.
class OcptLineDeltaHunk extends Equatable {
  /// The index, in the lines of the text the delta applies to, of the first line replaced — or of
  /// the line the [added] ones are inserted before when [removed] is empty.
  final int start;

  /// The lines the text held in this region.
  final List<String> removed;

  /// The lines the result holds in this region.
  final List<String> added;

  /// Create a hunk.
  const OcptLineDeltaHunk({required this.start, required this.removed, required this.added});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [start, removed, added];
}

/// The line patch turning a text into another, and — since it keeps the lines it removes — back:
/// what a screenplay revision stores against its parent, instead of a whole text.
///
/// Hunks are in document order and their [OcptLineDeltaHunk.start] is in the lines of the text the
/// delta applies to, so applying them is one pass. A delta is a pure value: it knows nothing of
/// revisions, and an empty one means the two texts are equal.
class OcptLineDelta extends Equatable {
  /// The version of the encoding [encode] writes.
  static const _encodingVersion = 1;

  /// Every change, in document order.
  final List<OcptLineDeltaHunk> hunks;

  /// Tell whether this delta changes nothing.
  bool get isEmpty => hunks.isEmpty;

  /// Create a delta.
  const OcptLineDelta(this.hunks);

  /// Read a delta [encode] wrote. Throws a [FormatException] when [encoded] is not one.
  factory OcptLineDelta.decode(String encoded) {
    final json = jsonDecode(encoded);
    if (json is! Map<String, dynamic> || json['v'] != _encodingVersion) {
      throw const FormatException('Not a line delta');
    }

    return OcptLineDelta([
      for (final entry in json['h'] as List<dynamic>)
        OcptLineDeltaHunk(
          start: (entry as List<dynamic>)[0] as int,
          removed: List<String>.from(entry[1] as List<dynamic>),
          added: List<String>.from(entry[2] as List<dynamic>),
        ),
    ]);
  }

  /// Write this delta as a text a revision row stores.
  String encode() => jsonEncode({
    'v': _encodingVersion,
    'h': [
      for (final hunk in hunks) [hunk.start, hunk.removed, hunk.added],
    ],
  });

  /// Get the delta undoing this one: applied to the text this one produces, it gives back the text
  /// this one applies to.
  OcptLineDelta invert() {
    var shift = 0;
    final inverted = <OcptLineDeltaHunk>[];
    for (final hunk in hunks) {
      inverted.add(
        OcptLineDeltaHunk(start: hunk.start + shift, removed: hunk.added, added: hunk.removed),
      );
      shift += hunk.added.length - hunk.removed.length;
    }

    return OcptLineDelta(inverted);
  }

  /// Apply this delta to [text], answering the result, or null when [text] is not what the delta
  /// was computed against (a removed line is not where it should be).
  String? applyTo(String text) => applyToLines(text.split('\n'))?.join('\n');

  /// Apply this delta to the [lines] of a text, answering the lines of the result, or null when
  /// the lines are not what the delta was computed against. What a chain of deltas is applied
  /// through, so the text is split and joined once for the whole chain and not at every step.
  List<String>? applyToLines(List<String> lines) {
    final result = <String>[];
    var cursor = 0;
    for (final hunk in hunks) {
      final end = hunk.start + hunk.removed.length;
      if (hunk.start < cursor || end > lines.length) {
        return null;
      }

      result.addAll(lines.sublist(cursor, hunk.start));
      if (!ocptLinesEqual(lines.sublist(hunk.start, end), hunk.removed)) {
        return null;
      }

      result.addAll(hunk.added);
      cursor = end;
    }

    result.addAll(lines.sublist(cursor));

    return result;
  }

  /// Read a delta [encode] wrote, or answer null when [encoded] is not one.
  static OcptLineDelta? tryDecode(String encoded) {
    OcptLineDelta? delta;
    try {
      delta = OcptLineDelta.decode(encoded);
    } on FormatException {
      delta = null;
    }

    return delta;
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [hunks];
}

/// Compute the [OcptLineDelta] turning [from] into [to], line by line.
OcptLineDelta ocptComputeLineDelta(String from, String to) {
  final fromLines = from.split('\n');
  final toLines = to.split('\n');

  final hunks = <OcptLineDeltaHunk>[];
  var i = 0;
  var j = 0;

  void closeRegion(int fromEnd, int toEnd) {
    if (i < fromEnd || j < toEnd) {
      hunks.add(
        OcptLineDeltaHunk(
          start: i,
          removed: fromLines.sublist(i, fromEnd),
          added: toLines.sublist(j, toEnd),
        ),
      );
    }
  }

  for (final block in ocptMatchingLineBlocks(fromLines, toLines)) {
    closeRegion(block.baseStart, block.otherStart);
    i = block.baseStart + block.length;
    j = block.otherStart + block.length;
  }
  closeRegion(fromLines.length, toLines.length);

  return OcptLineDelta(hunks);
}
