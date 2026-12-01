// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_texts.dart';

/// The card of one consistency alert wired to the workspace's alerts: a duplicate or a
/// contradiction according to its rule, its `View` bringing a row into view, its actions sent to
/// the bloc. A read-only preview withholds every action that writes.
///
/// [mode] is the mode whose dock hosts the card: a row edited in it is selected through
/// [onGoToObjectRequested] when it is given, any other row by switching to its mode.
class OcptConsistencyWiredCard extends StatelessWidget {
  /// The alert to show.
  final OcptConsistencyAlert alert;

  /// The alerts the card belongs to.
  final OcptConsistencyState state;

  /// The words of the card, read from [state].
  final OcptConsistencyTexts texts;

  /// The mode whose dock hosts the card.
  final OcptWorkspaceMode mode;

  /// Called with an object of [mode] to select it, or null when the mode has no such way: the
  /// workspace then opens the mode on the object.
  final ValueChanged<OcptConflictGoToRequest>? onGoToObjectRequested;

  /// Class constructor
  const OcptConsistencyWiredCard({
    super.key,
    required this.alert,
    required this.state,
    required this.texts,
    required this.mode,
    this.onGoToObjectRequested,
  });

  /// Build the wired card as a duplicate card or a contradiction card.
  @override
  Widget build(BuildContext context) {
    OcptConsistencyCardRow rowOf(OcptRowKey row) {
      final request = texts.goToOf(alert, row);

      return OcptConsistencyCardRow(
        place: texts.placeOf(row),
        addedBy: alert.rule.isDuplicate ? texts.addedByOf(row) : null,
        details: alert.rule.isDuplicate ? texts.detailsOf(alert.rule, row) : null,
        onViewRequested: request == null
            ? null
            : () => ocptGoToObject(
                context,
                mode: mode,
                request: request,
                handler: onGoToObjectRequested,
              ),
      );
    }

    if (!alert.rule.isDuplicate) {
      return OcptConsistencyContradictionCard(
        sentence: texts.sentenceOf(alert),
        row: rowOf(alert.rows.first),
      );
    }

    final isReadOnly = state.isReadOnly;

    return OcptConsistencyDuplicateCard(
      title: texts.titleOf(alert),
      rows: [for (final row in alert.rows) rowOf(row)],
      onMergeRequested: isReadOnly || alert.rule != OcptConsistencyRule.duplicateRole
          ? null
          : () =>
                ocptAddConsistencyEvent(context, OcptConsistencyMergeRequestedEvent(alert: alert)),
      onDismissRequested: isReadOnly
          ? null
          : () => ocptAddConsistencyEvent(
              context,
              OcptConsistencyDismissRequestedEvent(alert: alert),
            ),
    );
  }
}
