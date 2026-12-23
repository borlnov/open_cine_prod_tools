// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// One sequence of [OcptOnSetAttachScenesSheet].
typedef OcptOnSetSceneChoice = ({String id, String label});

/// The checklist of the sequences a sound is attached to, those of the day first, with an "OK"
/// button in a footer.
class OcptOnSetAttachScenesSheet extends StatelessWidget {
  /// The sequences, in the order to show them.
  final List<OcptOnSetSceneChoice> scenes;

  /// The ids of the sequences ticked.
  final Set<String> ticked;

  /// Called with the id of a sequence tapped, or null to withhold the choice.
  final ValueChanged<String>? onSceneToggled;

  /// Called when "OK" is pressed.
  final VoidCallback? onConfirmed;

  /// Called to go back to the body of the sheet.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetAttachScenesSheet({
    super.key,
    required this.scenes,
    required this.ticked,
    required this.onSceneToggled,
    required this.onConfirmed,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, the checklist and the footer.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetSoundOnlyAttachSequences, onClosed: onClosed),
        Expanded(
          child: ListView.builder(
            itemCount: scenes.length,
            itemBuilder: (context, index) {
              final scene = scenes[index];

              return OcptOnSetListRow(
                leading: Checkbox(
                  value: ticked.contains(scene.id),
                  onChanged: onSceneToggled == null ? null : (_) => onSceneToggled!(scene.id),
                ),
                title: Text(scene.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: onSceneToggled == null ? null : () => onSceneToggled!(scene.id),
              );
            },
          ),
        ),
        OcptOnSetSheetFooter(
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: onConfirmed,
              child: Text(tr.onSetSoundOnlyConfirm, style: ocptOnSetBoldLabel),
            ),
          ),
        ),
      ],
    );
  }
}
