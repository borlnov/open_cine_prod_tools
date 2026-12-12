// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The chips offering, once a shot is picked, to attach a sound to any of its takes or to one of
/// them.
class OcptOnSetAttachShotTakesSheet extends StatelessWidget {
  /// The code of the shot picked, which is the title.
  final String shotCode;

  /// The numbers of the takes of the shot, in order.
  final List<int> takeNumbers;

  /// Called with the number of the take chosen, or null for any take of the shot.
  final ValueChanged<int?>? onTakePicked;

  /// Called to go back to the body of the sheet.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetAttachShotTakesSheet({
    super.key,
    required this.shotCode,
    required this.takeNumbers,
    required this.onTakePicked,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, then a [Wrap] of chips.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final pick = onTakePicked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OcptOnSetSheetHeader(title: shotCode, onClosed: onClosed),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Wrap(
            spacing: metrics.gap,
            runSpacing: metrics.gap,
            children: [
              SizedBox(
                height: metrics.small,
                child: ActionChip(
                  visualDensity: ocptOnSetSmallDensity(metrics),
                  label: Text(tr.onSetSoundOnlyAnyTake),
                  onPressed: pick == null ? null : () => pick(null),
                ),
              ),
              for (final number in takeNumbers)
                SizedBox(
                  height: metrics.small,
                  child: ActionChip(
                    visualDensity: ocptOnSetSmallDensity(metrics),
                    label: Text('$number'),
                    onPressed: pick == null ? null : () => pick(number),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
