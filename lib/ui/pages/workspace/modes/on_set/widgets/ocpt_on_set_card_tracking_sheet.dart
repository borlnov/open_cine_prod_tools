// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet of the option tracking the offload of the physical cards: one switch row and the
/// sentence saying what the option is for.
class OcptOnSetCardTrackingSheet extends StatelessWidget {
  /// Whether the crew tracks its cards.
  final bool isTracking;

  /// Called with the value the switch was set to, or null to withhold the switch (a read-only
  /// preview).
  final ValueChanged<bool>? onChanged;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetCardTrackingSheet({
    super.key,
    required this.isTracking,
    required this.onChanged,
    required this.onClosed,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetCardsOptionTitle, onClosed: onClosed),
        SizedBox(
          height: metrics.medium,
          child: onChanged == null
              ? ListTile(
                  title: Text(tr.onSetCardsOptionSwitch),
                  trailing: Text(
                    isTracking ? tr.onSetCardsOptionStateOn : tr.onSetCardsOptionStateOff,
                  ),
                )
              : SwitchListTile(
                  title: Text(tr.onSetCardsOptionSwitch),
                  value: isTracking,
                  onChanged: onChanged,
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            tr.onSetCardsOptionHint,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
