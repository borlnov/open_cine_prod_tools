// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The banner of the on-set mode: the shot the mode is about — its code, what kind of shot it is
/// and where it stands.
///
/// It is at least [OcptOnSetMetrics.large] high, and taller only when its two lines of text need
/// it (the pointer metrics, a larger text size): its height depends on the text, never on the
/// shot's status, so the body under it does not move when the shot is validated.
class OcptOnSetShotBanner extends StatelessWidget {
  /// The shot the banner is about.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// Called to open the sheet of the shot, or null when there is none to open.
  final VoidCallback? onTap;

  /// Class constructor
  const OcptOnSetShotBanner({super.key, required this.shot, required this.isConsulted, this.onTap});

  /// Build the banner as a [ConstrainedBox] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final description = [
      if (shot.isSoundOnly) tr.shotListSoundOnlyCodeWord else shot.shotSize,
      if (!shot.isSoundOnly) shot.framing,
      if (shot.isMos && !shot.isSoundOnly) tr.onSetShotSheetWithoutSound,
    ].where((part) => part.isNotEmpty).join(" · ");
    final status = isConsulted
        ? tr.onSetConsulted
        : switch (shot.status) {
            OcptShotStatus.shot => tr.onSetStatusValidated,
            OcptShotStatus.retake => tr.onSetRedoShot,
            OcptShotStatus.toShoot => tr.onSetStatusInProgress,
          };

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: OcptOnSetMetrics.of(context).large),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            spacing: 12,
            children: [
              if (shot.isSoundOnly) const Icon(Icons.mic_none, size: 28),
              if (shot.needsCheck) Icon(Icons.circle, size: 12, color: ocptWarningColor(context)),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ocptShotCodeLabelOf(tr, shot),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.merge(
                        OcptOnSetTypography.of(context).shotCode,
                      ),
                    ),
                    if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Text(status, style: theme.textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}
