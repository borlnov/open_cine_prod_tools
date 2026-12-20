// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bar_access.dart';

/// The `Next up` of the help drawings: the access of the bottom bar, as it looks while its list is
/// the open one, or, on the wide layout, a short column of shot codes under its name.
class OcptOnSetHelpNextUp extends StatelessWidget {
  /// Whether the list is drawn as the column of the wide layout rather than as the access of the
  /// bottom bar.
  final bool isColumn;

  /// Whether the column has the line that sets it apart from what is on its right, which the
  /// drawing of a row of unknown height draws on the other side instead.
  final bool hasDivider;

  /// Class constructor
  const OcptOnSetHelpNextUp({super.key, required this.isColumn, this.hasDivider = true});

  /// Build the access or the column.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final theme = Theme.of(context);

    if (!isColumn) {
      return OcptOnSetBarAccess(
        label: tr.onSetNextUpTitle,
        icon: Icons.playlist_play,
        isOpen: true,
        onPressed: () {},
        width: 96,
        height: metrics.large,
        iconSize: 24,
        labelScale: MediaQuery.textScalerOf(context).scale(1),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: hasDivider
            ? Border(right: BorderSide(color: theme.colorScheme.onSetHairline))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              tr.onSetNextUpTitle,
              style: typography.largeLabel.copyWith(fontWeight: FontWeight.w700),
            ),
            for (final code in const ["2/4", "2/5", "3/1"])
              Text(
                code,
                style: typography.listCode.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}
