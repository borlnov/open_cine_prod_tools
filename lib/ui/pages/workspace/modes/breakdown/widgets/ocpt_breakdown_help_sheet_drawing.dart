// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_block.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_choice_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_heading_block.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_breakdown_labels.dart';

/// The state the drawn sheet shows as the current one.
const OcptBreakdownSceneStatus _ocptBreakdownHelpCurrentStatus =
    OcptBreakdownSceneStatus.inProgress;

/// The drawing of the help page on the scene sheet: the heading of the sample scene in the script,
/// and below it the state chips of the sheet it opens.
class OcptBreakdownHelpSheetDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBreakdownHelpSheetDrawing({super.key});

  /// Build the heading and the chips as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final heading = tr.breakdownHelpSampleHeading;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OcptBreakdownHelpSheet(
          children: [
            LayoutBuilder(
              builder: (context, constraints) => OcptBreakdownSceneHeadingBlock(
                block: OcptScriptWordBlock(
                  type: FountainLineType.sceneHeading,
                  text: heading,
                  startOffset: 0,
                  endOffset: heading.length,
                  words: [OcptScriptWord(text: heading, startOffset: 0, endOffset: heading.length)],
                ),
                previewLayout: OcptEditorPreviewLayout(
                  metrics: const OcptPageSetup.standard().toMetrics(),
                ),
                layoutScale: constraints.maxWidth < 420
                    ? OcptEditorPreviewLayout.compactLayoutScale
                    : 1,
                isSelected: true,
                targetCount: 1,
                sceneId: "help-scene",
                onTap: () {},
                isFollowedByBlankLine: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Icon(Icons.arrow_downward, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.breakdownSceneInspectorTitle("1"), style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final status in OcptBreakdownSceneStatus.values)
                      OcptBreakdownChoiceChip(
                        label: ocptBreakdownSceneStatusLabel(tr, status),
                        color: ocptBreakdownSceneStatusColor(context, status),
                        isSelected: status == _ocptBreakdownHelpCurrentStatus,
                        onTap: null,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
