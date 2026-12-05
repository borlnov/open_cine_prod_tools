// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_decision_line.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';

/// The card of a conflict about a value or an object that was decided: where it was, who decided
/// what and when, the result when it was written by hand, and the version the decision discarded,
/// readable until the conflict is retired thirty days later.
class OcptConflictFieldResolvedCard extends StatelessWidget {
  /// The decided card.
  final OcptFieldConflictCard card;

  /// Where the conflict was, or null to leave it out.
  final String? placeLabel;

  /// Resolves how a device is shown.
  final String Function(String deviceId) deviceLabel;

  /// Resolves how a raw value of the field is read.
  final String Function(Object? value) valueText;

  /// Class constructor
  const OcptConflictFieldResolvedCard({
    super.key,
    required this.card,
    required this.deviceLabel,
    required this.valueText,
    this.placeLabel,
  });

  /// Build the resolved card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final record = card.lastDecision!;
    final line = tr.conflictResolvedWhen(
      ocptConflictDecisionLine(tr, record, deviceLabel(record.deviceId), isField: true),
      formatRelativeTime(context, record.decidedAt),
    );
    final isRowChoice =
        record.choice == OcptConflictChoice.restore ||
        record.choice == OcptConflictChoice.leaveDeleted;
    final result = record.choice == OcptConflictChoice.edit
        ? valueText(ocptDecodeFieldValue(record.outcomeText))
        : null;
    final discarded = isRowChoice || record.discardedText.isEmpty
        ? null
        : valueText(ocptDecodeFieldValue(record.discardedText));
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: ocpt_theme.ocptMonospaceFontFamily,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (placeLabel != null) Text(placeLabel!, style: theme.textTheme.labelSmall),
            Text(line, style: theme.textTheme.bodySmall),
            if (result != null) ...[
              const SizedBox(height: 6),
              Text(tr.conflictResultVersion, style: theme.textTheme.labelSmall),
              Text(result, style: mono),
            ],
            if (discarded != null) ...[
              const SizedBox(height: 6),
              Text(
                tr.conflictDiscardedVersion,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                discarded.runes.length > 240
                    ? '${String.fromCharCodes(discarded.runes.take(240))}…'
                    : discarded,
                style: mono?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
