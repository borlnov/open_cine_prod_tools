// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_state.dart';

/// The rule moving the editor's right dock when the editing mode changes: what the dock shows, and
/// what it remembers having closed on its own.
abstract final class OcptEditorRightDockTransition {
  /// Compute how the right dock's active tab and its "auto-closed" memory should change when the
  /// editing mode becomes [newMode], applied identically by `OcptEditorBloc`'s mode toggle and
  /// its load once the persisted mode is known.
  ///
  /// - becoming a mode with no preview tab while that tab is active closes the dock and remembers
  ///   it in `autoClosedRightDockTab` (the styled mode has no preview tab at all, and
  ///   neither has a read-only preview, whose whole centre already *is* the formatted screenplay);
  /// - becoming a mode that has one again, with the dock closed and a tab remembered, reopens it on
  ///   that tab and forgets it, unless the layout is compact ([isCompactLayout]): the dock would
  ///   open as a drawer over the text, so it stays closed and the tab stays remembered, for the
  ///   toolbar to open or for the width to bring back;
  /// - any other combination (the syntax tab active, the dock already closed with nothing
  ///   remembered, switching to the mode it's already in, …) is left untouched — in particular,
  ///   this never touches a dock the user closed by hand (which never leaves anything in
  ///   `autoClosedRightDockTab` to restore, since every explicit close/tab-selection clears it).
  static ({
    OcptEditorRightDockTab? rightDockTab,
    bool forceRightDockTabValue,
    OcptEditorRightDockTab? autoClosedRightDockTab,
    bool forceAutoClosedRightDockTabValue,
  })
  of({
    required OcptEditorMode newMode,
    required bool isReadOnly,
    required OcptEditorRightDockTab? rightDockTab,
    required OcptEditorRightDockTab? autoClosedRightDockTab,
    bool isCompactLayout = false,
  }) {
    final isPreviewTabAvailable = OcptEditorState.isPreviewTabAvailableFor(
      mode: newMode,
      isReadOnly: isReadOnly,
    );

    if (!isPreviewTabAvailable && rightDockTab == OcptEditorRightDockTab.preview) {
      return (
        rightDockTab: null,
        forceRightDockTabValue: true,
        autoClosedRightDockTab: OcptEditorRightDockTab.preview,
        forceAutoClosedRightDockTabValue: false,
      );
    }
    if (isPreviewTabAvailable &&
        !isCompactLayout &&
        rightDockTab == null &&
        autoClosedRightDockTab != null) {
      return (
        rightDockTab: autoClosedRightDockTab,
        forceRightDockTabValue: false,
        autoClosedRightDockTab: null,
        forceAutoClosedRightDockTabValue: true,
      );
    }
    return (
      rightDockTab: rightDockTab,
      forceRightDockTabValue: false,
      autoClosedRightDockTab: autoClosedRightDockTab,
      forceAutoClosedRightDockTabValue: false,
    );
  }
}
