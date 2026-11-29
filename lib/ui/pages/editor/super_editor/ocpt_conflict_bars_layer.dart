// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_spans.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_wysiwyg_line_mapping.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:super_editor/super_editor.dart';

/// Where one conflicting passage stands in the styled document: the first and the last node it
/// covers, and the card it belongs to.
class OcptConflictBarTarget {
  /// The id of the card the passage belongs to.
  final String groupId;

  /// The id of the first node of the passage.
  final String firstNodeId;

  /// The id of the last node of the passage.
  final String lastNodeId;

  /// Class constructor
  const OcptConflictBarTarget({
    required this.groupId,
    required this.firstNodeId,
    required this.lastNodeId,
  });
}

/// What the styled editor needs to mark its conflicting passages: where they stand in its text,
/// the tooltip of their bar (already translated) and what a click on one does.
class OcptConflictBars {
  /// Where the conflicting passages stand in the text.
  final List<OcptConflictSpan> spans;

  /// The distance of the bar from the left edge of the document, in logical pixels: in the page's
  /// left margin, left of the scene numbers, scaled with the zoom.
  final double left;

  /// The tooltip of the bar.
  final String tooltip;

  /// Called with a card and the global position of the click on its bar.
  final void Function(String groupId, Offset globalPosition) onTapped;

  /// Class constructor
  const OcptConflictBars({
    required this.spans,
    required this.left,
    required this.tooltip,
    required this.onTapped,
  });

  /// Get the layer drawing the bars over [document], or null when there is no passage to mark.
  ///
  /// The title page's text and nodes ([titlePage], in that order) come first and are not part of
  /// the body [mapping] is scoped to.
  SuperEditorLayerBuilder? layerBuilder(
    BuildContext context,
    MutableDocument document,
    OcptWysiwygLineMapping mapping,
    (int prefixLength, int nodeCount) titlePage,
  ) {
    if (spans.isEmpty) {
      return null;
    }

    String nodeIdAt(int offset) {
      final index = mapping.nodeIndexOfCharOffset(max(0, offset - titlePage.$1)) + titlePage.$2;

      return document.getNodeAt(index.clamp(0, document.nodeCount - 1))!.id;
    }

    return OcptConflictBarsLayerBuilder(
      targets: [
        for (final span in spans)
          OcptConflictBarTarget(
            groupId: span.groupId,
            firstNodeId: nodeIdAt(span.startOffset),
            lastNodeId: nodeIdAt(span.endOffset),
          ),
      ],
      color: ocptWarningColor(context),
      left: left,
      tooltip: tooltip,
      onTapped: onTapped,
    );
  }
}

/// The thickness of the accent bar, in logical pixels.
const _ocptConflictBarWidth = 3.0;

/// The width of the strip a click on the bar is caught in, in logical pixels.
const _ocptConflictBarHitWidth = 14.0;

/// A [SuperEditorLayerBuilder] drawing an accent bar in the left margin along each conflicting
/// passage, a layer above the document that no component builder has to know about: the bar spans
/// from the first node of the passage to its last, the blank lines between them included, in the
/// page simulation and in the fluid surface alike (both mount the same editor).
///
/// A click on the bar reports the card and where the click was, for the popover to open there.
class OcptConflictBarsLayerBuilder implements SuperEditorLayerBuilder {
  /// The passages to mark.
  final List<OcptConflictBarTarget> targets;

  /// The colour of the bar.
  final Color color;

  /// The distance of the bar from the left edge of the document, in logical pixels.
  final double left;

  /// The tooltip of the bar.
  final String tooltip;

  /// Called with a card and the global position of the click on its bar.
  final void Function(String groupId, Offset globalPosition) onTapped;

  /// Class constructor
  const OcptConflictBarsLayerBuilder({
    required this.targets,
    required this.color,
    required this.left,
    required this.tooltip,
    required this.onTapped,
  });

  /// Build the layer drawing the bars over the document of [editContext].
  @override
  ContentLayerWidget build(BuildContext context, SuperEditorContext editContext) =>
      _OcptConflictBarsLayer(
        document: editContext.document,
        targets: targets,
        color: color,
        left: left,
        tooltip: tooltip,
        onTapped: onTapped,
      );
}

/// The layer of [OcptConflictBarsLayerBuilder].
class _OcptConflictBarsLayer extends DocumentLayoutLayerStatelessWidget {
  /// The document the targets name nodes of.
  final Document document;

  /// The passages to mark.
  final List<OcptConflictBarTarget> targets;

  /// The colour of the bar.
  final Color color;

  /// The distance of the bar from the left edge of the document, in logical pixels.
  final double left;

  /// The tooltip of the bar.
  final String tooltip;

  /// Called with a card and the global position of the click on its bar.
  final void Function(String groupId, Offset globalPosition) onTapped;

  /// Class constructor
  const _OcptConflictBarsLayer({
    required this.document,
    required this.targets,
    required this.color,
    required this.left,
    required this.tooltip,
    required this.onTapped,
  });

  /// Build one bar per target whose nodes the layout knows.
  @override
  Widget buildWithDocumentLayout(BuildContext context, DocumentLayout documentLayout) {
    final bars = <Widget>[];
    for (final target in targets) {
      final first = document.getNodeById(target.firstNodeId);
      final last = document.getNodeById(target.lastNodeId);
      if (first == null || last == null) {
        continue;
      }

      final rect = documentLayout.getRectForSelection(
        DocumentPosition(nodeId: first.id, nodePosition: first.beginningPosition),
        DocumentPosition(nodeId: last.id, nodePosition: last.endPosition),
      );
      if (rect == null) {
        continue;
      }

      bars.add(
        Positioned(
          left: max(0, left - 2),
          top: rect.top,
          width: _ocptConflictBarHitWidth,
          height: rect.height,
          child: Builder(
            builder: (barContext) {
              void open() {
                final box = barContext.findRenderObject()! as RenderBox;
                onTapped(target.groupId, box.localToGlobal(box.size.center(Offset.zero)));
              }

              return Semantics(
                button: true,
                label: tooltip,
                onTap: open,
                child: FocusableActionDetector(
                  mouseCursor: SystemMouseCursors.click,
                  actions: {
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        open();

                        return null;
                      },
                    ),
                  },
                  child: Tooltip(
                    message: tooltip,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => onTapped(target.groupId, details.globalPosition),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Container(width: _ocptConflictBarWidth, color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    return Stack(children: bars);
  }
}
