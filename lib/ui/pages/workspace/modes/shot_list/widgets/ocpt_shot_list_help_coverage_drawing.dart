// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_coverage_summary.dart';

/// The index, in the sample sentence, of the first word of the covered passage.
const int _firstWordIndex = 3;

/// The index, in the sample sentence, of the last word of the covered passage.
const int _lastWordIndex = 4;

/// The id of the one scene the drawing is about.
const String _sceneId = "help-scene";

/// The drawing of the help page on the coverage: the sample line with its first and last word
/// marked, and under it what the inspector's coverage section then shows.
class OcptShotListHelpCoverageDrawing extends StatelessWidget {
  /// Class constructor
  const OcptShotListHelpCoverageDrawing({super.key});

  /// Build the sheet and the summary as a [Column].
  @override
  Widget build(BuildContext context) {
    final text = Tr.of(context).shotListHelpSampleAction;
    final words = text.split(" ");
    final startOffset = text.indexOf(words[_firstWordIndex]);
    final lastWord = words[_lastWordIndex];
    final endOffset = text.indexOf(lastWord, startOffset) + lastWord.length;
    final range = OcptShotCoverageRange(
      id: "help-range",
      sceneId: _sceneId,
      startOffset: startOffset,
      endOffset: endOffset,
      coveredTextDigest: "",
      isStale: false,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sheet(text: text, startOffset: startOffset, endOffset: endOffset),
        const SizedBox(height: 8),
        OcptShotCoverageSummary(
          layout: OcptScriptWordLayout.of(sceneId: _sceneId, sceneText: text),
          ownRanges: [range],
          otherShotsRanges: const {},
          staleRangeIds: const {},
          onSelectRequested: () {},
          onClearAll: null,
        ),
      ],
    );
  }
}

/// The white sheet of [OcptShotListHelpCoverageDrawing]: the line, with the covered passage
/// tinted and a numbered badge before its first word and after its last one.
class _Sheet extends StatelessWidget {
  /// The sample line.
  final String text;

  /// The offset where the covered passage starts.
  final int startOffset;

  /// The offset where the covered passage ends.
  final int endOffset;

  /// Class constructor
  const _Sheet({required this.text, required this.startOffset, required this.endOffset});

  /// Build the sheet as a white box around the line.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const style = TextStyle(
      fontFamily: OcptEditorPreviewLayout.fontFamily,
      fontSize: 12,
      height: 1.5,
      color: Colors.black,
    );

    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text.rich(
          TextSpan(
            style: style,
            children: [
              TextSpan(text: text.substring(0, startOffset)),
              const WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Badge(number: 1)),
              TextSpan(
                text: text.substring(startOffset, endOffset),
                style: TextStyle(backgroundColor: scheme.primary.withValues(alpha: 0.35)),
              ),
              const WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Badge(number: 2)),
              TextSpan(text: text.substring(endOffset)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small numbered badge set in the line.
class _Badge extends StatelessWidget {
  /// The number written in the badge.
  final int number;

  /// Class constructor
  const _Badge({required this.number});

  /// Build the badge as a small filled circle.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
        child: Text("$number", style: TextStyle(fontSize: 10, height: 1, color: scheme.onPrimary)),
      ),
    );
  }
}
