// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The short sheet asking the nature of a sound-only take about to be recorded: four large buttons,
/// two to a row.
class OcptOnSetSoundOnlyKindsSheet extends StatelessWidget {
  /// The title of the sheet, naming the sound-only take about to be made (`Sound only 3`).
  final String title;

  /// Called with the nature chosen, or null to withhold the choice.
  final ValueChanged<OcptSoundOnlyKind>? onKindSelected;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetSoundOnlyKindsSheet({
    super.key,
    required this.title,
    required this.onKindSelected,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, then the two rows of buttons.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    const kinds = [
      OcptSoundOnlyKind.wildLines,
      OcptSoundOnlyKind.ambience,
      OcptSoundOnlyKind.roomTone,
      OcptSoundOnlyKind.effect,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OcptOnSetSheetHeader(title: title, onClosed: onClosed),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Column(
            spacing: metrics.gap,
            children: [
              for (var row = 0; row < kinds.length; row += 2)
                Row(
                  spacing: metrics.gap,
                  children: [
                    for (final kind in kinds.sublist(row, row + 2))
                      Expanded(
                        child: OutlinedButton(
                          style: ocptOnSetLargeButtonStyle(
                            metrics,
                            OcptOnSetTypography.of(context),
                          ),
                          onPressed: onKindSelected == null ? null : () => onKindSelected!(kind),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                ocptSoundOnlyKindLabel(tr, kind),
                                maxLines: 1,
                                style: ocptOnSetBoldLabel,
                              ),
                              if (kind == OcptSoundOnlyKind.wildLines)
                                Text(
                                  tr.onSetSoundOnlyKindsHintLines,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
