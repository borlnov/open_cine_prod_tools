// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_caret_mapping.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_search.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_wysiwyg_codec.dart';
import 'package:super_editor/super_editor.dart';

/// Carry out a scene jump request in a styled editor: moves the selection to the node a source
/// character offset falls in, focuses the editor and scrolls the node into view.
///
/// The document, the editor and the line mapping are resolved through callbacks at call time,
/// since the styled editor replaces all of them whenever its text is rebuilt from outside.
final class OcptStyledJumpHandler {
  /// Resolves the document the jump lands in.
  final MutableDocument Function() _documentOf;

  /// Resolves the composer holding the selection.
  final DocumentComposer Function() _composerOf;

  /// Resolves the editor executing the selection request.
  final Editor Function() _editorOf;

  /// Resolves the node-index to source-line mapping of the text the document represents.
  final OcptWysiwygLineMapping Function() _mappingOf;

  /// Resolves the number of leading title-page nodes the document starts with.
  final int Function() _titlePageNodeCountOf;

  /// Resolves the number of leading characters the title page consumes in the source text.
  final int Function() _titlePagePrefixLengthOf;

  /// The key bound to the document layout, used to resolve a node's on-screen component.
  final GlobalKey _documentLayoutKey;

  /// The focus node of the styled editor, focused when a jump is applied.
  final FocusNode _focusNode;

  /// Whether the owning widget is still mounted.
  final bool Function() _isMounted;

  /// Tell whether the owning widget is still mounted.
  bool get mounted => _isMounted();

  /// Get the document the jump lands in.
  MutableDocument get _document => _documentOf();

  /// Get the composer holding the selection.
  DocumentComposer get _composer => _composerOf();

  /// Get the editor executing the selection request.
  Editor get _editor => _editorOf();

  /// Create an [OcptStyledJumpHandler].
  OcptStyledJumpHandler({
    required this._documentOf,
    required this._composerOf,
    required this._editorOf,
    required this._mappingOf,
    required this._titlePageNodeCountOf,
    required this._titlePagePrefixLengthOf,
    required this._documentLayoutKey,
    required this._focusNode,
    required this._isMounted,
  });

  /// Get the line of [text], the full source text, the node [nodeId] sits on, resolved through the
  /// mapping (a node's index is no longer always its source line, now that blank source lines are
  /// folded into metadata instead of being their own node), or null when it is unknown or sits in
  /// a title-page field: those have no source line the body-scoped mapping can resolve, so the raw
  /// preview and the scene panel keep showing the line last reported.
  ///
  /// The mapping is scoped to the body, but every consumer of the reported line (the scene panel,
  /// the inspector, the caret restore, the notice about a changed passage) reads it against the
  /// full text: the lines the title page takes are added.
  int? lineOfNode(String? nodeId, String text) {
    if (nodeId == null) {
      return null;
    }

    final nodeIndex = _document.getNodeIndexById(nodeId);
    if (nodeIndex < _titlePageNodeCountOf()) {
      return null;
    }

    final prefix = text.substring(0, _titlePagePrefixLengthOf().clamp(0, text.length));

    return _mappingOf().lineOfNodeIndex(nodeIndex - _titlePageNodeCountOf()) +
        '\n'.allMatches(prefix).length;
  }

  /// Read where the caret stands in the text [text], whose caret line is [caretLine], when the
  /// editor has the focus and the caret is in the body of the text: the character offset its line
  /// starts at and its offset in its block. Null when there is nothing to put back.
  ///
  /// What keeps the caret in place when a text arrives while someone writes (another replica's,
  /// merged): read before the editor is rebuilt, put back by [restoreCaret].
  ({String text, int lineCharOffset, int offsetInNode})? captureCaret(String text, int caretLine) {
    final selection = _composer.selection;
    if (selection == null || !selection.isCollapsed || !_focusNode.hasFocus) {
      return null;
    }

    final position = selection.extent.nodePosition;
    if (_document.getNodeIndexById(selection.extent.nodeId) < _titlePageNodeCountOf() ||
        position is! TextNodePosition) {
      return null;
    }

    var lineCharOffset = 0;
    for (var line = 0; line < caretLine; line++) {
      final next = text.indexOf('\n', lineCharOffset);
      if (next < 0) {
        break;
      }

      lineCharOffset = next + 1;
    }

    return (text: text, lineCharOffset: lineCharOffset, offsetInNode: position.offset);
  }

  /// Put the caret [caret] [captureCaret] read back on the same place of [newText], the text the
  /// editor was just rebuilt from: the block holding the character its line started at, mapped
  /// through what changed, at the same offset in the block when it holds that many characters.
  void restoreCaret(({String text, int lineCharOffset, int offsetInNode})? caret, String newText) {
    if (caret == null || !mounted) {
      return;
    }

    final mapped = ocptMapCaretOffset(from: caret.text, to: newText, offset: caret.lineCharOffset);
    final prefix = _titlePagePrefixLengthOf();
    final node = _document.getNodeAt(
      _mappingOf().nodeIndexOfCharOffset(mapped <= prefix ? 0 : mapped - prefix) +
          _titlePageNodeCountOf(),
    );
    if (node is! TextNode) {
      return;
    }

    _editor.execute([
      ChangeSelectionRequest(
        DocumentSelection.collapsed(
          position: DocumentPosition(
            nodeId: node.id,
            nodePosition: TextNodePosition(
              offset: caret.offsetInNode > node.text.length ? node.text.length : caret.offsetInNode,
            ),
          ),
        ),
        SelectionChangeType.placeCaret,
        SelectionReason.contentChange,
      ),
    ]);
  }

  /// Move the styled editor's selection to the start of the node containing [charOffset] of the
  /// line mapping's own source text, focus the editor, and scroll the target node's component
  /// into view.
  void apply(int charOffset) {
    if (!mounted || _document.nodeCount == 0) {
      return;
    }

    // [charOffset] is always relative to the full source text (scenes only ever exist in the
    // body, so it's always at or past the title page's own prefix, but the subtraction is clamped
    // defensively anyway); `_mapping` itself is body-scoped, so its own resolved node index needs
    // `_titlePageNodeCountOf()` added back before it means anything to `_document`.
    final bodyCharOffset = charOffset <= _titlePagePrefixLengthOf()
        ? 0
        : charOffset - _titlePagePrefixLengthOf();
    final nodeIndex = _mappingOf().nodeIndexOfCharOffset(bodyCharOffset) + _titlePageNodeCountOf();
    final node = _document.getNodeAt(nodeIndex);
    if (node == null) {
      return;
    }

    _editor.execute([
      ChangeSelectionRequest(
        DocumentSelection.collapsed(
          position: DocumentPosition(
            nodeId: node.id,
            nodePosition: const TextNodePosition(offset: 0),
          ),
        ),
        SelectionChangeType.placeCaret,
        ocptProgrammaticNavigationSelectionReason,
      ),
    ]);
    _focusNode.requestFocus();

    final component = (_documentLayoutKey.currentState as DocumentLayout?)?.getComponentByNodeId(
      node.id,
    );
    if (component == null) {
      return;
    }

    // Every `DocumentComponent` is also a `State` (super_editor's own mixin is declared `on
    // State<...>`), so this cast is safe; it sidesteps this widget's `component` being typed as
    // the narrower `DocumentComponent` interface, which doesn't expose `context`/`mounted`.
    final componentState = component as State;
    if (componentState.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          componentState.context,
          alignment: 0.3,
          duration: const Duration(milliseconds: 200),
        ),
      );
    }
  }
}
