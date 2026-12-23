// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table_constants.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_status_pill.dart';

/// The code of the shot the drawings are about.
const String _shotCode = "2/1";

/// The width of the shot code column.
const double _codeWidth = 52;

/// The width of the status column.
const double _statusWidth = 76;

/// The drawing of the help page on opening a shot: the selected row of the table, and under it the
/// inspector's header for that shot.
class OcptShotListHelpRowDrawing extends StatelessWidget {
  /// Class constructor
  const OcptShotListHelpRowDrawing({super.key});

  /// Build the row, an arrow and the inspector header as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final fixed =
                ocptShotListTableSelectionBarWidth +
                ocptShotListTableGutterWidth +
                3 * ocptShotListTableColumnGap +
                _codeWidth +
                _statusWidth;

            return OcptShotListRow(
              shot: _sampleShot(tr.shotListHelpSampleFraming),
              sequenceHeading: "",
              columns: const [
                OcptShotListTableColumn.shot,
                OcptShotListTableColumn.framing,
                OcptShotListTableColumn.status,
              ],
              widths: [_codeWidth, constraints.maxWidth - fixed, _statusWidth],
              isSelected: true,
              placements: const [],
              onTap: () {},
            );
          },
        ),
        const SizedBox(height: 6),
        Icon(Icons.arrow_downward, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "${tr.shotListRightDockInspectorTabLabel} · "
                    "${tr.shotListInspectorHeaderTitle(_shotCode)}",
                    style: theme.textTheme.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const OcptShotStatusPill(status: OcptShotStatus.toShoot),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Make the shot of the drawing, framed as [framing].
  OcptShot _sampleShot(String framing) => OcptShot(
    id: "help-shot",
    screenplayId: "help",
    sceneId: "help-scene",
    orphanedHeading: null,
    position: 1,
    shotSize: "",
    abbreviation: "",
    framing: framing,
    cameraMove: "",
    lens: "",
    recordingFormat: "",
    estimatedDurationMs: null,
    shootingDay: null,
    plannedTakes: null,
    sound: "",
    status: OcptShotStatus.toShoot,
    difficultySet: 1,
    difficultyCamera: 1,
    difficultyActing: 1,
    difficultySound: 1,
    notes: "",
    locationNotes: "",
    needsCheck: false,
    checkReason: null,
    characters: const [],
    coverageRanges: const [],
    code: _shotCode,
    averageDifficulty: 1,
  );
}
