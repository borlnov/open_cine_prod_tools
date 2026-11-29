// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';

/// The card of a conflict that was decided: who decided what and when, and the version the
/// decision discarded, readable until the conflict is retired thirty days later.
class OcptConflictResolvedCard extends StatelessWidget {
  /// The decided card.
  final OcptConflictGroup group;

  /// Where the conflict was, or null to leave it out.
  final String? locationLabel;

  /// Resolves how a device is shown.
  final String Function(String deviceId) deviceLabel;

  /// Class constructor
  const OcptConflictResolvedCard({
    super.key,
    required this.group,
    required this.deviceLabel,
    this.locationLabel,
  });

  /// Build the resolved card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final record = group.record!;
    final line = tr.conflictResolvedWhen(
      ocptConflictDecisionLine(tr, record, deviceLabel(record.deviceId)),
      formatRelativeTime(context, record.resolvedAt),
    );
    final discarded = switch (record.choice) {
      OcptConflictChoice.keep || OcptConflictChoice.reopened => group.loserText,
      OcptConflictChoice.takeOther => group.winnerText,
      OcptConflictChoice.edit => group.loserText,
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (locationLabel != null) Text(locationLabel!, style: theme.textTheme.labelSmall),
            Text(line, style: theme.textTheme.bodySmall),
            if (record.choice == OcptConflictChoice.edit && record.resolvedText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(tr.conflictResultVersion, style: theme.textTheme.labelSmall),
              Text(
                record.resolvedText,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: ocpt_theme.ocptMonospaceFontFamily,
                ),
              ),
            ],
            if (discarded.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                tr.conflictDiscardedVersion,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                discarded.length > 240 ? '${discarded.substring(0, 240)}…' : discarded,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: ocpt_theme.ocptMonospaceFontFamily,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
