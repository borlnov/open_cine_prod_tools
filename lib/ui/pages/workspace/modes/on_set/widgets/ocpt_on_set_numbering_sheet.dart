// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The short sheet choosing how a device names its files: in sequence, or after the slate. Each
/// choice is a list row with a grey sentence under it, and pressing one applies it.
class OcptOnSetNumberingSheet extends StatelessWidget {
  /// The title of the device the sheet is about, as it is shown (`Camera A`, `Son`).
  final String deviceName;

  /// The way the device names its files now.
  final OcptFileNumbering current;

  /// Called with the way chosen, or null when the choice is withheld.
  final ValueChanged<OcptFileNumbering>? onChosen;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetNumberingSheet({
    super.key,
    required this.deviceName,
    required this.current,
    required this.onChosen,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, then a row and its sentence for each way.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final choose = onChosen;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetNumberingTitle(deviceName), onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.large),
            children: [
              for (final numbering in OcptFileNumbering.values) ...[
                OcptOnSetListRow(
                  leading: Icon(
                    current == numbering
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(ocptFileNumberingLabel(tr, numbering)),
                  onTap: choose == null ? null : () => choose(numbering),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, metrics.gap),
                  child: Text(
                    numbering == OcptFileNumbering.sequential
                        ? tr.onSetNumberingSequentialHint
                        : tr.onSetNumberingSlateHint,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
