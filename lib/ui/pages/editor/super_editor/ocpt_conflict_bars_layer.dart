// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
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

  /// The tooltip of the bar.
  final String tooltip;

  /// Called with a card and the global position of the click on its bar.
  final void Function(String groupId, Offset globalPosition) onTapped;

  /// Class constructor
  const OcptConflictBarsLayerBuilder({
    required this.targets,
    required this.color,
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

  /// The tooltip of the bar.
  final String tooltip;

  /// Called with a card and the global position of the click on its bar.
  final void Function(String groupId, Offset globalPosition) onTapped;

  /// Class constructor
  const _OcptConflictBarsLayer({
    required this.document,
    required this.targets,
    required this.color,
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
          left: 0,
          top: rect.top,
          width: _ocptConflictBarHitWidth,
          height: rect.height,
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
    }

    return Stack(children: bars);
  }
}
