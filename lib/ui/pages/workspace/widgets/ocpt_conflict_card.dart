// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// How many characters of a whole text a card shows before it is cut: a whole text can be a whole
/// screenplay.
const _ocptConflictFullTextPreviewLength = 240;

/// The card of one open conflict: where it is, the version that stayed in the text and the one
/// that was lost (who wrote each, and when), and the actions that decide it.
///
/// The same card sits in the `Conflicts` tab, in the popover of a conflicting passage and in the
/// scene inspector's group; [locationLabel] is null where the place is already obvious. An action
/// is **withheld, not disabled**, when its callback is null: a read-only preview passes none, and
/// "take the other" is null when the passage that stayed can no longer be found. The widget asks
/// through its callbacks and never writes by itself.
class OcptConflictCard extends StatelessWidget {
  /// The card to show.
  final OcptConflictGroup group;

  /// Where the conflict is (`Screenplay › Scene 4 › Passage`), or null to leave it out.
  final String? locationLabel;

  /// Resolves how a device is shown: "You", its name, or its presence label.
  final String Function(String deviceId) deviceLabel;

  /// What the version that stayed is called, or null for the usual `Kept`.
  final String? keptLabel;

  /// Called to keep the version in the text, or null to withhold the action.
  final VoidCallback? onKeepRequested;

  /// Called to put the lost version in the text, or null to withhold the action.
  final VoidCallback? onTakeOtherRequested;

  /// Called to open the editor composing the result by hand, or null to withhold the action.
  final VoidCallback? onEditRequested;

  /// Called to scroll to the passage, or null to withhold the action.
  final VoidCallback? onGoToRequested;

  /// Called with the id of a candidate of a reopened conflict to put it in the text, or null to
  /// withhold the action.
  final ValueChanged<String>? onTakeCandidateRequested;

  /// Tell whether any action is offered.
  bool get _hasActions =>
      onKeepRequested != null ||
      onTakeOtherRequested != null ||
      onEditRequested != null ||
      onGoToRequested != null;

  /// Class constructor
  const OcptConflictCard({
    super.key,
    required this.group,
    required this.deviceLabel,
    this.locationLabel,
    this.keptLabel,
    this.onKeepRequested,
    this.onTakeOtherRequested,
    this.onEditRequested,
    this.onGoToRequested,
    this.onTakeCandidateRequested,
  });

  /// Build the conflict card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final isReopened = group.verdict.phase == OcptConflictPhase.reopened;
    final candidates = group.verdict.candidates;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (locationLabel != null) ...[
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: ocptWarningColor(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(locationLabel!, style: theme.textTheme.labelSmall)),
                ],
              ),
              if (group.sceneHeading.isNotEmpty && !group.isFullText)
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 14),
                  child: Text(
                    group.sceneHeading,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: ocpt_theme.ocptMonospaceFontFamily,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (group.isFullText) ...[
              Text(tr.conflictFullTextNote, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
            ],
            if (isReopened) ...[
              Text(
                tr.conflictReopenedNote(
                  group.verdict.standing.map((d) => deviceLabel(d.deviceId)).toSet().join(', '),
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: ocptWarningColor(context)),
              ),
              const SizedBox(height: 8),
            ],
            if (!isReopened) ...[
              OcptConflictVersion(
                label: keptLabel ?? tr.conflictKeptLabel,
                who: deviceLabel(group.winnerDeviceId),
                when: formatRelativeTime(context, group.detectedAt),
                text: group.currentText,
                isKept: true,
                hasText: !group.isFullText,
              ),
              const SizedBox(height: 8),
              OcptConflictVersion(
                label: tr.conflictLostLabel,
                who: deviceLabel(group.loserDeviceId),
                when: formatRelativeTime(context, group.detectedAt),
                text: _truncated(group.otherText),
                isKept: false,
              ),
            ] else
              for (final candidate in candidates) ...[
                OcptConflictVersion(
                  label: !group.isPresentKnown
                      ? tr.conflictVersionNeutralLabel
                      : candidate == group.verdict.located
                      ? (keptLabel ?? tr.conflictKeptLabel)
                      : tr.conflictLostLabel,
                  who: deviceLabel(candidate.deviceId),
                  when: formatRelativeTime(context, candidate.decidedAt),
                  text: _truncated(candidate.outcomeText),
                  isKept: candidate == group.verdict.located,
                ),
                if (candidate != group.verdict.located && onTakeCandidateRequested != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => onTakeCandidateRequested!(candidate.id),
                      child: Text(tr.conflictActionTakeVersion),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            if (!group.isFullText && !group.canTakeOther && onKeepRequested != null) ...[
              const SizedBox(height: 8),
              Text(
                tr.conflictPassageGoneNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_hasActions) ...[
              const SizedBox(height: 10),
              _OcptConflictActions(
                onKeepRequested: onKeepRequested,
                onTakeOtherRequested: onTakeOtherRequested,
                onEditRequested: onEditRequested,
                onGoToRequested: onGoToRequested,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Get [text] cut to a short preview when the card is about a whole text.
  String _truncated(String text) =>
      group.isFullText && text.runes.length > _ocptConflictFullTextPreviewLength
      ? '${String.fromCharCodes(text.runes.take(_ocptConflictFullTextPreviewLength))}…'
      : text;
}

/// One version of a conflict: its header (who, when) and its text in the screenplay's own font.
class OcptConflictVersion extends StatelessWidget {
  /// What the version is called (`Kept`, `Lost`).
  final String label;

  /// Who wrote it.
  final String who;

  /// How long ago, already formatted.
  final String when;

  /// The text of the version.
  final String text;

  /// Whether this is the version that stays in the text, which the card tints.
  final bool isKept;

  /// Whether [text] is shown at all: a whole text that stayed is the screenplay itself.
  final bool hasText;

  /// Class constructor
  const OcptConflictVersion({
    super.key,
    required this.label,
    required this.who,
    required this.when,
    required this.text,
    required this.isKept,
    this.hasText = true,
  });

  /// Build the version as a [Container] carrying its header and text.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr.conflictVersionAuthorship(label, who, when),
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (hasText) ...[
            const SizedBox(height: 4),
            Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: ocpt_theme.ocptMonospaceFontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Get how the decision [record] reads in a resolved card's history line (`Julie kept…`), given the
/// label of its author.
String ocptConflictDecisionLine(Tr tr, OcptConflictDecision record, String who) =>
    switch (record.choice) {
      // The decisions about a deleted row have no card yet: they read like the nearest passage one.
      OcptConflictChoice.takeOther ||
      OcptConflictChoice.restore => tr.conflictResolvedTakeOther(who),
      OcptConflictChoice.edit => tr.conflictResolvedEdit(who),
      OcptConflictChoice.keep || OcptConflictChoice.leaveDeleted => tr.conflictResolvedKeep(who),
    };

/// The row of actions of a conflict card: the ones whose callback is null are left out.
class _OcptConflictActions extends StatelessWidget {
  /// Called to keep the version in the text.
  final VoidCallback? onKeepRequested;

  /// Called to put the lost version in the text.
  final VoidCallback? onTakeOtherRequested;

  /// Called to compose the result by hand.
  final VoidCallback? onEditRequested;

  /// Called to scroll to the passage.
  final VoidCallback? onGoToRequested;

  /// Class constructor
  const _OcptConflictActions({
    required this.onKeepRequested,
    required this.onTakeOtherRequested,
    required this.onEditRequested,
    required this.onGoToRequested,
  });

  /// Build the actions as a [Wrap].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        if (onKeepRequested != null)
          FilledButton(onPressed: onKeepRequested, child: Text(tr.conflictActionKeep)),
        if (onTakeOtherRequested != null)
          OutlinedButton(onPressed: onTakeOtherRequested, child: Text(tr.conflictActionTakeOther)),
        if (onEditRequested != null)
          OutlinedButton(onPressed: onEditRequested, child: Text(tr.conflictActionEdit)),
        if (onGoToRequested != null)
          TextButton(onPressed: onGoToRequested, child: Text(tr.conflictActionGoTo)),
      ],
    );
  }
}

/// The text of a version in its neutral box, in the screenplay's own font.
class OcptConflictVersionText extends StatelessWidget {
  /// The text of the version.
  final String text;

  /// Class constructor
  const OcptConflictVersionText({super.key, required this.text});

  /// Build the text as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(fontFamily: ocpt_theme.ocptMonospaceFontFamily),
      ),
    );
  }
}
