// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// One chip of [OcptOnSetAttachments]: what a sound is attached to, with the cross taking it off
/// when its callback is not null.
typedef OcptOnSetAttachmentChip = ({String label, VoidCallback? onRemoved});

/// The "Attached to" line of a sound-only take: one chip per attachment, each with a cross, or
/// "Attached to nothing", then the "Attach…" chip.
class OcptOnSetAttachments extends StatelessWidget {
  /// The chips, in order.
  final List<OcptOnSetAttachmentChip> chips;

  /// Called to open the choices of what to attach to, or null to withhold the chip.
  final VoidCallback? onAttachRequested;

  /// Class constructor
  const OcptOnSetAttachments({super.key, required this.chips, required this.onAttachRequested});

  /// Build the line as a [Column]: its label, then a [Wrap] of chips.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: metrics.gap,
      children: [
        Text(
          chips.isEmpty ? tr.onSetSoundOnlyAttachedToNothing : tr.onSetSoundOnlyAttachedTo,
          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        Wrap(
          spacing: metrics.gap,
          runSpacing: metrics.gap,
          children: [
            for (final chip in chips)
              SizedBox(
                height: metrics.small,
                child: InputChip(
                  visualDensity: ocptOnSetSmallDensity(metrics),
                  label: Text(chip.label),
                  onDeleted: chip.onRemoved,
                ),
              ),
            if (onAttachRequested != null)
              SizedBox(
                height: metrics.small,
                child: ActionChip(
                  visualDensity: ocptOnSetSmallDensity(metrics),
                  avatar: const Icon(Icons.link, size: 18),
                  label: Text(tr.onSetSoundOnlyAttach),
                  onPressed: onAttachRequested,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
