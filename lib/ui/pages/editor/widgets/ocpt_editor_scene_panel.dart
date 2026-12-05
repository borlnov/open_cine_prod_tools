// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_current_scene_index.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The collapsible left panel listing the screenplay's scenes.
///
/// Each entry shows the scene's number (when the heading carries one) and its heading text; the
/// scene containing the editor caret is highlighted. Clicking an entry asks the editor to move
/// its caret to that scene's start (via [onSceneSelected]).
///
/// Width-agnostic: it fills whatever width its parent gives it (an `OcptWorkspaceDock` in
/// practice), and no longer owns its own background.
class OcptEditorScenePanel extends StatelessWidget {
  /// The scene headings to list, in source order.
  final List<FountainSceneHeading> scenes;

  /// The 0-based source line the editor caret is currently on, used to highlight the current
  /// scene.
  final int currentLine;

  /// Called when a scene is clicked, with the character offset its heading starts at.
  final ValueChanged<int> onSceneSelected;

  /// The indexes of the scenes holding an open conflict, each marked with a dot.
  final Set<int> conflictedSceneIndexes;

  /// Class constructor
  const OcptEditorScenePanel({
    super.key,
    required this.scenes,
    required this.currentLine,
    required this.onSceneSelected,
    this.conflictedSceneIndexes = const {},
  });

  /// Build the editor scene panel as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentIndex = currentSceneIndexFor(scenes, currentLine);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  Tr.of(context).editorScenesPanelTitle,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text(
                "${scenes.length}",
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: scenes.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    Tr.of(context).editorScenesEmptyHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: scenes.length,
                  itemBuilder: (context, index) => _SceneEntry(
                    scene: scenes[index],
                    isCurrent: index == currentIndex,
                    hasConflict: conflictedSceneIndexes.contains(index),
                    onTap: () => onSceneSelected(scenes[index].sourceRange.startOffset),
                  ),
                ),
        ),
      ],
    );
  }
}

/// One clickable scene row of the panel: the scene number (when present) followed by the heading
/// text, highlighted when the scene contains the editor caret.
class _SceneEntry extends StatelessWidget {
  /// The scene heading this row displays.
  final FountainSceneHeading scene;

  /// Whether this scene contains the editor caret.
  final bool isCurrent;

  /// Whether the scene holds an open conflict, marked with a dot.
  final bool hasConflict;

  /// Called when the row is clicked.
  final VoidCallback onTap;

  /// Class constructor
  const _SceneEntry({
    required this.scene,
    required this.isCurrent,
    required this.hasConflict,
    required this.onTap,
  });

  /// Build the scene entry as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sceneNumber = scene.sceneNumber;

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: ColoredBox(
        color: isCurrent ? theme.colorScheme.primary.withValues(alpha: 0.14) : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sceneNumber != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    sceneNumber,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  scene.headingText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isCurrent
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
              if (hasConflict)
                Tooltip(
                  message: Tr.of(context).conflictSceneDotTooltip,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6, top: 4),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: ocptWarningColor(context),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
