// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_aspect_ratio.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_pages.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_panel_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_status_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_board.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';

/// The smallest height of the header of a shot, a finger's room.
const double _headerMinHeight = 48;

/// The gap left between two frames of a shot.
const double _frameGap = 10;

/// The shot list's board on a narrow window: the selected sequence's shots one under the other,
/// each a one-line header over its images.
///
/// It only reads. Pressing a header selects the shot, which opens its inspector, and pressing an
/// image opens the images of the whole sequence full screen.
class OcptStoryboardCompactBoard extends StatelessWidget {
  /// The selected sequence, whose shots the board lists.
  final OcptShotSequence sequence;

  /// Class constructor
  const OcptStoryboardCompactBoard({super.key, required this.sequence});

  /// Build the board as a [ListView] of the shots.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = context.watch<OcptShotListBloc>().state;
    final shots = sequence.imageShots;
    final panelsByShotId = mode.storyboardSnapshot?.panelsByShotId ?? const {};

    if (shots.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          Tr.of(context).shotListShotsEmptyHint,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }

    final pages = ocptStoryboardPagesOf(shots: shots, panelsByShotId: panelsByShotId);

    return OcptRevealScrollTarget(
      indexOf: (tableName, rowId) => OcptStoryboardBoard.rowIndexOf(shots, tableName, rowId),
      builder: (context, controller) => ListView.separated(
        controller: controller,
        itemCount: shots.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final shot = shots[index];
          return _OcptStoryboardCompactShot(
            key: ValueKey(shot.id),
            shot: shot,
            panels: panelsByShotId[shot.id] ?? const [],
            isSelected: shot.id == mode.selectedShotId,
            onSelected: () => context.read<OcptShotListBloc>().add(
              OcptShotListShotSelectedEvent(shotId: shot.id),
            ),
            onPanelOpened: (panelId) => OcptStoryboardViewerDialog.show(
              context,
              pages: pages,
              initialIndex: pages.indexWhere((page) => page.panel.id == panelId),
            ),
          );
        },
      ),
    );
  }
}

/// One shot of the narrow board: its header over its images.
class _OcptStoryboardCompactShot extends StatelessWidget {
  /// The shot shown.
  final OcptShot shot;

  /// The panels of [shot], in order.
  final List<OcptStoryboardPanel> panels;

  /// Whether this is the selected shot.
  final bool isSelected;

  /// Called when the header is pressed.
  final VoidCallback onSelected;

  /// Called with the id of a panel holding an image when it is pressed.
  final ValueChanged<String> onPanelOpened;

  /// Class constructor
  const _OcptStoryboardCompactShot({
    super.key,
    required this.shot,
    required this.panels,
    required this.isSelected,
    required this.onSelected,
    required this.onPanelOpened,
  });

  /// Build the header over the images, or over the hint of a shot with no panel.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    const panelSize = OcptStoryboardPanelSize.small;
    final width = panelSize.height * ocptAspectRatioOf(shot.recordingFormat);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The header's own material, which the list clips: the highlight and the splash would
        // otherwise be painted on the workspace's, over what is around the board.
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey("shot-list-compact-board-header-${shot.code}"),
            onTap: onSelected,
            mouseCursor: ocpt_theme.ocptClickableCursor,
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
                    : null,
                borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _headerMinHeight),
                child: Row(
                  children: [
                    Text(
                      shot.code,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontFamily: ocptMonospaceFontFamily,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    OcptShotStatusPill(status: shot.status),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [
                          shot.shotSize,
                          shot.cameraMove,
                        ].where((value) => value.isNotEmpty).join(" · "),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mutedStyle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (panels.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(Tr.of(context).shotListBoardNoPanelYetHint, style: mutedStyle),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, panel) in panels.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: _frameGap),
                    child: OcptStoryboardPanelFrame(
                      panel: panel,
                      rank: index + 1,
                      total: panels.length,
                      width: width,
                      height: panelSize.height,
                      isSelected: false,
                      isReadOnly: true,
                      onTap: panel.imagePath == null ? null : () => onPanelOpened(panel.id),
                      onReplaceRequested: null,
                      onDeleteRequested: null,
                      activeAnnotationTool: null,
                      selectedAnnotationId: null,
                      onAnnotationDrawn: null,
                      onLabelPlaced: null,
                      onAnnotationSelected: null,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
