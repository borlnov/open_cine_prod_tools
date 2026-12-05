// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_work_list.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The head of a conflict card: the amber dot and the place of what the conflict is about.
class OcptConflictCardPlace extends StatelessWidget {
  /// Where the conflict is (`Shot list › Scene 12 › Shot 12/1 › Description`).
  final String label;

  /// Class constructor
  const OcptConflictCardPlace({super.key, required this.label});

  /// Build the place as a [Row].
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: ocptWarningColor(context), shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.labelSmall)),
      ],
    ),
  );
}

/// The card of one open conflict about a value: where it is, the version that stayed (who wrote
/// it, and when), the versions that were set aside, and the actions that decide it.
///
/// The same card sits in the `Conflicts` tab and in the inspector group of the object. An action
/// is **withheld, not disabled**, when its callback is null: a read-only preview passes none. The
/// widget asks through its callbacks and never writes by itself.
///
/// Once decisions made apart disagree ([OcptFieldConflictCard.isReopened]) the card says who
/// decided differently and lists each outcome, each with its own `Take this version`; a card with
/// several values set aside by a chain of merges lists them in the same way.
class OcptConflictFieldCard extends StatelessWidget {
  /// The card to show.
  final OcptFieldConflictCard card;

  /// Where the conflict is, or null to leave it out.
  final String? placeLabel;

  /// Resolves how a device is shown: "You", its name, or its presence label.
  final String Function(String deviceId) deviceLabel;

  /// Resolves how a raw value of the field is read.
  final String Function(Object? value) valueText;

  /// Called to keep the version in place, or null to withhold the action.
  final VoidCallback? onKeepRequested;

  /// Called to put the only version set aside in place, or null to withhold the action.
  final VoidCallback? onTakeOtherRequested;

  /// Called with a version set aside to put it in place, or null to withhold the action.
  final ValueChanged<OcptFieldVersion>? onTakeVersionRequested;

  /// Called to open the editor composing the result by hand, or null to withhold the action.
  final VoidCallback? onEditRequested;

  /// Called to select the object, or null to withhold the action.
  final VoidCallback? onGoToRequested;

  /// Tell whether any action is offered.
  bool get _hasActions =>
      onKeepRequested != null ||
      onTakeOtherRequested != null ||
      onEditRequested != null ||
      onGoToRequested != null;

  /// Class constructor
  const OcptConflictFieldCard({
    super.key,
    required this.card,
    required this.deviceLabel,
    required this.valueText,
    this.placeLabel,
    this.onKeepRequested,
    this.onTakeOtherRequested,
    this.onTakeVersionRequested,
    this.onEditRequested,
    this.onGoToRequested,
  });

  /// Build the field conflict card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final isReopened = card.isReopened;
    final isListed = isReopened || card.others.length > 1;
    final kept = card.kept;
    // Two values that read alike once formatted (a rounded number) show the raw value too.
    String shown(Object? value, Object? sibling) {
      final text = valueText(value);

      return text == valueText(sibling) && !ocptSameFieldValue(value, sibling)
          ? '$text ($value)'
          : text;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (placeLabel != null) OcptConflictCardPlace(label: placeLabel!),
            if (isReopened) ...[
              Text(
                tr.conflictReopenedNote(
                  {
                    for (final decision in card.openRows.expand((row) => row.verdict.standing))
                      deviceLabel(decision.deviceId),
                  }.join(', '),
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: ocptWarningColor(context)),
              ),
              const SizedBox(height: 8),
            ],
            if (card.isPresentKnown) ...[
              OcptConflictVersion(
                label: tr.conflictKeptLabel,
                who: deviceLabel(kept.deviceId),
                when: formatRelativeTime(context, kept.at),
                text: shown(kept.value, card.others.firstOrNull?.value),
                isKept: true,
              ),
              const SizedBox(height: 8),
            ],
            for (final other in card.others) ...[
              OcptConflictVersion(
                label: !card.isPresentKnown ? tr.conflictVersionNeutralLabel : tr.conflictLostLabel,
                who: deviceLabel(other.deviceId),
                when: formatRelativeTime(context, other.at),
                text: shown(other.value, kept.value),
                isKept: false,
              ),
              if (isListed && onTakeVersionRequested != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => onTakeVersionRequested!(other),
                    child: Text(tr.conflictActionTakeVersion),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (_hasActions)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (onKeepRequested != null && card.isPresentKnown)
                    FilledButton(onPressed: onKeepRequested, child: Text(tr.conflictActionKeep)),
                  if (onTakeOtherRequested != null && !isListed)
                    OutlinedButton(
                      onPressed: onTakeOtherRequested,
                      child: Text(tr.conflictActionTakeOther),
                    ),
                  if (onEditRequested != null)
                    OutlinedButton(onPressed: onEditRequested, child: Text(tr.conflictActionEdit)),
                  if (onGoToRequested != null)
                    TextButton(
                      onPressed: onGoToRequested,
                      child: Text(tr.conflictActionGoToObject),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The card of an edit that met a delete: who deleted the object while who edited it, the values
/// that were edited with their labels, and the actions that decide it.
class OcptConflictDeletedCard extends StatelessWidget {
  /// The card to show.
  final OcptFieldConflictCard card;

  /// Where the object is, or null to leave it out.
  final String? placeLabel;

  /// Resolves how a device is shown: "You", its name, or its presence label.
  final String Function(String deviceId) deviceLabel;

  /// The sentence saying who deleted what while who edited it.
  final String sentence;

  /// The values that were edited, each as a line `Field: value`.
  final List<String> editedLines;

  /// What the editor was doing inside the object, in words, or null when nobody added work in it.
  final String? workSummary;

  /// Where the first rows of that work are, one place each.
  final List<String> workPlaces;

  /// How many rows of that work [workPlaces] leaves out.
  final int workMoreCount;

  /// What the card says besides, one sentence each: why the object cannot be restored, where what
  /// was added went.
  final List<String> notes;

  /// Called to bring the object back with the edits, or null to withhold the action.
  final VoidCallback? onRestoreRequested;

  /// Called to leave the object deleted, or null to withhold the action.
  final VoidCallback? onLeaveDeletedRequested;

  /// Called to select the object, or null to withhold the action.
  final VoidCallback? onGoToRequested;

  /// Class constructor
  const OcptConflictDeletedCard({
    super.key,
    required this.card,
    required this.deviceLabel,
    required this.sentence,
    required this.editedLines,
    this.workSummary,
    this.workPlaces = const [],
    this.workMoreCount = 0,
    this.notes = const [],
    this.placeLabel,
    this.onRestoreRequested,
    this.onLeaveDeletedRequested,
    this.onGoToRequested,
  });

  /// Build the edit-versus-delete card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final head = card.head;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (placeLabel != null) OcptConflictCardPlace(label: placeLabel!),
            Text(sentence, style: theme.textTheme.bodySmall),
            if (card.isReopened) ...[
              const SizedBox(height: 8),
              Text(
                tr.conflictReopenedNote(
                  {
                    for (final decision in card.openRows.expand((row) => row.verdict.standing))
                      deviceLabel(decision.deviceId),
                  }.join(', '),
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: ocptWarningColor(context)),
              ),
            ],
            if (editedLines.isNotEmpty) ...[
              const SizedBox(height: 8),
              OcptConflictVersion(
                label: tr.conflictEditsLabel,
                who: deviceLabel(head.loserDeviceId),
                when: formatRelativeTime(context, head.detectedAt),
                text: editedLines.join('\n'),
                isKept: false,
              ),
            ],
            if (workSummary != null) ...[
              const SizedBox(height: 8),
              OcptConflictWorkList(
                summary: workSummary!,
                places: workPlaces,
                moreCount: workMoreCount,
              ),
            ],
            for (final note in notes) ...[
              const SizedBox(height: 8),
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (onRestoreRequested != null ||
                onLeaveDeletedRequested != null ||
                onGoToRequested != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (onRestoreRequested != null)
                    FilledButton(
                      onPressed: onRestoreRequested,
                      child: Text(tr.conflictActionRestore),
                    ),
                  if (onLeaveDeletedRequested != null)
                    OutlinedButton(
                      onPressed: onLeaveDeletedRequested,
                      child: Text(tr.conflictActionLeaveDeleted),
                    ),
                  if (onGoToRequested != null)
                    TextButton(
                      onPressed: onGoToRequested,
                      child: Text(tr.conflictActionGoToObject),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
