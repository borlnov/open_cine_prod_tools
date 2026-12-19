// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The band shown while another shot than the current one is viewed: it names the current shot and
/// brings back to it with one tap. It is filled with the accent, and ends in a chevron.
class OcptOnSetLiveBand extends StatelessWidget {
  /// The shot being shot, or null while there is none.
  final OcptShot? liveShot;

  /// Called when the band is tapped.
  final VoidCallback onRestored;

  /// Class constructor
  const OcptOnSetLiveBand({super.key, required this.liveShot, required this.onRestored});

  /// Build the band as an [InkWell] over a [ColoredBox] filled with the accent.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final shot = liveShot;
    final color = theme.colorScheme.onPrimary;

    return ColoredBox(
      color: theme.colorScheme.primary,
      child: InkWell(
        onTap: onRestored,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: OcptOnSetMetrics.of(context).small),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Text(
                    shot == null
                        ? tr.onSetBackToLive
                        : tr.onSetLiveBand(ocptShotCodeLabelOf(tr, shot)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(color: color),
                  ),
                ),
                Icon(Icons.chevron_right, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
