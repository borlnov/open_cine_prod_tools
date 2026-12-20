// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The intents behind the keyboard shortcuts of the screenplay editor page.
sealed class OcptEditorPageIntent extends Intent {
  /// Class constructor
  const OcptEditorPageIntent();
}

/// The intent behind the Ctrl+S / Cmd+S shortcut: save the screenplay now.
final class OcptEditorSaveIntent extends OcptEditorPageIntent {
  /// Class constructor
  const OcptEditorSaveIntent();
}

/// The intent behind the Ctrl+Shift+M / Cmd+Shift+M shortcut: toggle the styled/raw editing mode.
final class OcptEditorModeToggleIntent extends OcptEditorPageIntent {
  /// Class constructor
  const OcptEditorModeToggleIntent();
}

/// The intent behind the Ctrl+F / Cmd+F shortcut: open the find/replace bar on find.
final class OcptEditorFindIntent extends OcptEditorPageIntent {
  /// Class constructor
  const OcptEditorFindIntent();
}

/// The intent behind the Ctrl+H / Cmd+H shortcut: open the find/replace bar on replace.
final class OcptEditorReplaceIntent extends OcptEditorPageIntent {
  /// Class constructor
  const OcptEditorReplaceIntent();
}

/// The intent behind the Escape shortcut: close the find/replace bar.
final class OcptEditorCloseFindIntent extends OcptEditorPageIntent {
  /// Class constructor
  const OcptEditorCloseFindIntent();
}
