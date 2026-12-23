// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_scene.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_tag.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_target.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_block.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_script_block.dart';

/// The index, in the sample sentence, of the first word of the passage the drawings tag.
const int _ocptBreakdownHelpFirstWordIndex = 1;

/// The index, in the sample sentence, of the last word of the passage the drawings tag.
const int _ocptBreakdownHelpLastWordIndex = 2;

/// The id of the one scene the drawings are about.
const String _ocptBreakdownHelpSceneId = "help-scene";

/// The id of the one element the drawings tag.
const String _ocptBreakdownHelpTargetId = "help-element";

/// How far a drawn tag has got, which is how the sample sentence of [OcptBreakdownHelpLine] is
/// painted.
enum OcptBreakdownHelpLineState {
  /// No click yet: every word is plain.
  plain,

  /// The first word of the passage has been clicked.
  anchored,

  /// The last word has been clicked too: the passage waits for its element.
  ranged,

  /// The passage is tagged with the sample element.
  tagged,
}

/// Get the words of [text], each with its offsets, as the script view cuts a block.
List<OcptScriptWord> _wordsOf(String text) {
  final words = <OcptScriptWord>[];
  var start = 0;
  for (final word in text.split(" ")) {
    words.add(OcptScriptWord(text: word, startOffset: start, endOffset: start + word.length));
    start += word.length + 1;
  }

  return words;
}

/// Get the passage of [words] the drawings tag, from its first word to its last.
String _passageOf(String text, List<OcptScriptWord> words) => text.substring(
  words[_ocptBreakdownHelpFirstWordIndex].startOffset,
  words[_ocptBreakdownHelpLastWordIndex].endOffset,
);

/// Get the passage the drawings tag in the sample sentence of the language in use.
String ocptBreakdownHelpPassageOf(BuildContext context) {
  final text = Tr.of(context).breakdownHelpSampleAction;

  return _passageOf(text, _wordsOf(text));
}

/// Get the element the drawings tag the sample passage with.
OcptBreakdownTarget ocptBreakdownHelpTargetOf(BuildContext context) => OcptBreakdownTarget(
  kind: OcptBreakdownTargetKind.element,
  id: _ocptBreakdownHelpTargetId,
  name: Tr.of(context).breakdownHelpSampleElement,
  category: OcptElementCategory.prop,
  status: null,
  sceneIds: const [_ocptBreakdownHelpSceneId],
  occurrenceCount: 1,
);

/// A sheet of white paper holding the lines of a script, drawn the way the script view draws its
/// own sheet and with the same Courier type, whatever the theme.
class OcptBreakdownHelpSheet extends StatelessWidget {
  /// The lines the sheet holds.
  final List<Widget> children;

  /// Class constructor
  const OcptBreakdownHelpSheet({super.key, required this.children});

  /// Build the sheet as a white box around [children].
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );
}

/// The sample action line of the drawings, mounted as the script view mounts a line of its own
/// ([OcptBreakdownScriptBlock]) and painted for how far the tag has got ([state]).
class OcptBreakdownHelpLine extends StatelessWidget {
  /// How far the tag of the sample passage has got.
  final OcptBreakdownHelpLineState state;

  /// Class constructor
  const OcptBreakdownHelpLine({super.key, required this.state});

  /// Build the line as an [OcptBreakdownScriptBlock] over the sample sentence, scaled to the room
  /// it has.
  @override
  Widget build(BuildContext context) {
    final text = Tr.of(context).breakdownHelpSampleAction;
    final words = _wordsOf(text);
    final first = words[_ocptBreakdownHelpFirstWordIndex];
    final last = words[_ocptBreakdownHelpLastWordIndex];
    final tags = state == OcptBreakdownHelpLineState.tagged
        ? [
            OcptBreakdownTag(
              id: "help-tag",
              sceneId: _ocptBreakdownHelpSceneId,
              targetKind: OcptBreakdownTargetKind.element,
              targetId: _ocptBreakdownHelpTargetId,
              startOffset: first.startOffset,
              endOffset: last.endOffset,
              taggedText: _passageOf(text, words),
              needsCheck: false,
            ),
          ]
        : <OcptBreakdownTag>[];
    final target = ocptBreakdownHelpTargetOf(context);

    return LayoutBuilder(
      builder: (context, constraints) => OcptBreakdownScriptBlock(
        scene: OcptBreakdownScene(
          id: _ocptBreakdownHelpSceneId,
          position: 0,
          heading: Tr.of(context).breakdownHelpSampleHeading,
          sceneNumber: null,
          charStart: 0,
          charEnd: text.length,
          status: OcptBreakdownSceneStatus.toDo,
          notes: "",
          tags: tags,
          episodeNumber: null,
        ),
        block: OcptScriptWordBlock(
          type: FountainLineType.action,
          text: text,
          startOffset: 0,
          endOffset: text.length,
          words: words,
        ),
        targetById: {(target.kind, target.id): target},
        hiddenLegendKeys: const {},
        selectedTargetRef: null,
        previewLayout: OcptEditorPreviewLayout(metrics: const OcptPageSetup.standard().toMetrics()),
        layoutScale: constraints.maxWidth < 420 ? OcptEditorPreviewLayout.compactLayoutScale : 1,
        isFollowedByBlankLine: false,
        onTargetSelected: (kind, id, sceneId) {},
        onWordClicked: null,
        pendingTagAnchor: state == OcptBreakdownHelpLineState.anchored
            ? (
                sceneId: _ocptBreakdownHelpSceneId,
                wordStartOffset: first.startOffset,
                wordEndOffset: first.endOffset,
              )
            : null,
        pendingTagRange: state == OcptBreakdownHelpLineState.ranged
            ? (
                sceneId: _ocptBreakdownHelpSceneId,
                startOffset: first.startOffset,
                endOffset: last.endOffset,
                taggedText: _passageOf(text, words),
                // Past the sentence, so that no popover is mounted under the line.
                closingWordStartOffset: -1,
                closingWordEndOffset: -1,
              )
            : null,
        candidates: const [],
        onPopoverCancelled: () {},
        onPopoverTargetLinked: (kind, id) {},
        onPopoverElementCreationRequested: (category, name) {},
        locations: const [],
        onPopoverSetCreationRequested: (locationId, name) {},
        onOpenInResourcesRequested: () {},
      ),
    );
  }
}

/// The number of a step of a drawing, in a small round badge.
class OcptBreakdownHelpStepBadge extends StatelessWidget {
  /// The number written in the badge.
  final int number;

  /// Class constructor
  const OcptBreakdownHelpStepBadge({super.key, required this.number});

  /// Build the badge as a filled circle holding [number].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Text(
        "$number",
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onPrimary),
      ),
    );
  }
}
