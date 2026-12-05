// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_scene.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_legend.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_scene_bars.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_category_legend.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_breakdown_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The breakdown mode's left dock: one row per scene, each showing its number — with a small ⚠
/// beside it while the scene holds at least one tag a save could not re-anchor
/// (`OcptBreakdownTag.needsCheck`), mirroring `OcptShotListSequencePanel`'s own mark on a flagged
/// shot's code — heading, a bar per category (or role/set kind) its tags cover and how many
/// distinct things are tagged in it, and its own breakdown status on the right — then, under a
/// divider, the category legend ([OcptBreakdownCategoryLegend]).
///
/// Width-agnostic, like the shot list's own sequence panel: it fills whatever width its parent
/// `OcptWorkspaceDock` gives it and owns no background of its own. Clicking a row selects that
/// scene, which is what both `OcptBreakdownScriptView` and the scene inspector read off — this
/// panel itself never scrolls the script view to it, since the two are siblings of the same shell
/// rather than one driving the other. The legend's own callbacks pass straight through: this panel
/// hosts it (the legend sits in the left dock, under the scenes) without knowing anything
/// about what a hidden key does to the script view.
///
/// The ⚠ mark is its own tappable region ([onWarningTapped]), separate from the row's own click
/// ([onSceneSelected]): the row only selects the scene, exactly as
/// `OcptBreakdownSceneSelectedEvent` always has, while the mark is the fix's own way in — the mode
/// answers it the way a script view heading's click already is, landing the user on the inspector's
/// own "to check" callout (ADR 0030, decision 4).
class OcptBreakdownScenePanel extends StatelessWidget {
  /// The scenes to list, in source order.
  final List<OcptBreakdownScene> scenes;

  /// `{(kind, id): target}`, built once by the mode from the loaded snapshot's targets, so each
  /// row resolves its own tags' categories without walking the whole target list.
  final OcptBreakdownTargetsById targetById;

  /// The id of the selected scene, or null if none is.
  final String? selectedSceneId;

  /// Called with a scene's id when its row is clicked.
  final ValueChanged<String> onSceneSelected;

  /// Called with a scene's id when its own ⚠ warning mark is clicked — the mark [_SceneEntry] shows
  /// only while the scene holds a flagged tag. Unlike [onSceneSelected], which only selects the
  /// scene, this is meant to lead straight to the fix: the mode answers it the way a script view
  /// heading's click already is, opening the right dock on the `Inspector` tab so the scene's own
  /// "to check" callout is what the user lands on (ADR 0030, decision 4).
  final ValueChanged<String> onWarningTapped;

  /// The category legend's own rows, already built by `ocptBreakdownLegendEntriesOf` from the
  /// loaded snapshot's targets.
  final List<OcptBreakdownLegendEntry> legendEntries;

  /// The legend keys currently hidden from the script view's own highlighting.
  final Set<OcptBreakdownLegendKey> hiddenLegendKeys;

  /// Called with a legend entry's key when its row is clicked, toggling whether it is hidden.
  final ValueChanged<OcptBreakdownLegendKey> onLegendEntryToggled;

  /// Called when the legend's `Show all` action is clicked.
  final VoidCallback onShowAllLegendKeysRequested;

  /// Class constructor
  const OcptBreakdownScenePanel({
    super.key,
    required this.scenes,
    required this.targetById,
    required this.selectedSceneId,
    required this.onSceneSelected,
    required this.onWarningTapped,
    required this.legendEntries,
    required this.hiddenLegendKeys,
    required this.onLegendEntryToggled,
    required this.onShowAllLegendKeysRequested,
  });

  /// Build the breakdown scene panel as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final doneCount = scenes.where((scene) => scene.status == OcptBreakdownSceneStatus.done).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(tr.breakdownScenesPanelTitle, style: theme.textTheme.titleSmall),
              ),
              Text(
                tr.breakdownScenesDoneCount(doneCount, scenes.length),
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
                    tr.breakdownScenesEmptyHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : OcptRevealScrollTarget(
                  indexOf: _sceneIndexOf,
                  builder: (context, controller) => ListView.builder(
                    controller: controller,
                    itemCount: scenes.length,
                    itemBuilder: (context, index) => _SceneEntry(
                      scene: scenes[index],
                      targetById: targetById,
                      isSelected: scenes[index].id == selectedSceneId,
                      onTap: () => onSceneSelected(scenes[index].id),
                      onWarningTap: () => onWarningTapped(scenes[index].id),
                    ),
                  ),
                ),
        ),
        const Divider(height: 1),
        OcptBreakdownCategoryLegend(
          entries: legendEntries,
          hiddenKeys: hiddenLegendKeys,
          onEntryToggled: onLegendEntryToggled,
          onShowAllRequested: onShowAllLegendKeysRequested,
        ),
      ],
    );
  }

  /// Get the index of the entry of the scene a `scenes` row names, or null for any other row.
  int? _sceneIndexOf(String tableName, String rowId) {
    if (tableName != 'scenes') {
      return null;
    }
    final index = scenes.indexWhere((scene) => scene.id == rowId);

    return index < 0 ? null : index;
  }
}

/// One scene of the panel: its own clickable row, a ⚠ beside its number when it holds a flagged
/// tag.
class _SceneEntry extends StatelessWidget {
  /// The scene this entry shows.
  final OcptBreakdownScene scene;

  /// `{(kind, id): target}`, forwarded from [OcptBreakdownScenePanel].
  final OcptBreakdownTargetsById targetById;

  /// Whether this scene is the selected one.
  final bool isSelected;

  /// Called when this entry is clicked.
  final VoidCallback onTap;

  /// Called when this entry's own ⚠ warning mark is clicked — shown only while [scene] holds a
  /// flagged tag, and never while it doesn't.
  final VoidCallback onWarningTap;

  /// Class constructor
  const _SceneEntry({
    required this.scene,
    required this.targetById,
    required this.isSelected,
    required this.onTap,
    required this.onWarningTap,
  });

  /// Build the scene entry as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final buckets = ocptBreakdownSceneBarBucketsOf(scene, targetById);
    final targetCount = ocptBreakdownSceneTargetsOf(scene, targetById).length;

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: ColoredBox(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  scene.displayNumber,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (scene.tags.any((tag) => tag.needsCheck))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    message: tr.breakdownTagNeedsCheckTooltip,
                    child: InkWell(
                      onTap: onWarningTap,
                      mouseCursor: ocpt_theme.ocptClickableCursor,
                      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 12,
                        color: ocptWarningColor(context),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scene.heading,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isSelected
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    if (buckets.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 3,
                        runSpacing: 3,
                        children: [for (final bucket in buckets) _CategoryBar(bucket: bucket)],
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      tr.breakdownSceneElementsCount(targetCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              OcptConflictRowMark(
                tableName: 'scenes',
                rowId: scene.id,
                mode: OcptWorkspaceMode.breakdown,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  ocptBreakdownSceneStatusLabel(tr, scene.status),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ocptBreakdownSceneStatusColor(context, scene.status),
                    fontWeight: FontWeight.w600,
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

/// The narrowest a category bar is ever drawn, in logical pixels — one target still reads as a bar
/// rather than a dot.
const double _ocptBreakdownBarMinWidth = 10;

/// How much wider a category bar grows per additional target it counts, in logical pixels.
const double _ocptBreakdownBarWidthPerTarget = 5;

/// The widest a category bar is ever drawn, in logical pixels — past this, the bar stops growing so
/// one very common category can't push a scene's whole row out of shape.
const double _ocptBreakdownBarMaxWidth = 48;

/// The height every category bar is drawn at, in logical pixels.
const double _ocptBreakdownBarHeight = 5;

/// One small rounded colour bar of a scene's row, tooltipped with the category (or role/set) it
/// counts.
class _CategoryBar extends StatelessWidget {
  /// The bucket this bar draws.
  final OcptBreakdownSceneBarBucket bucket;

  /// Class constructor
  const _CategoryBar({required this.bucket});

  /// Build the category bar as a [Tooltip].
  @override
  Widget build(BuildContext context) => Tooltip(
    message: ocptBreakdownSceneBarBucketLabel(Tr.of(context), bucket),
    child: Container(
      height: _ocptBreakdownBarHeight,
      width: (_ocptBreakdownBarMinWidth + bucket.count * _ocptBreakdownBarWidthPerTarget).clamp(
        _ocptBreakdownBarMinWidth,
        _ocptBreakdownBarMaxWidth,
      ),
      decoration: BoxDecoration(
        color: Color(bucket.color),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      ),
    ),
  );
}
