// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deleted_row_restore.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_field_labels.dart';

/// Get the request to bring the object [card] is about into view, or null when the object is
/// edited in no mode.
OcptConflictGoToRequest? ocptConflictGoToRequestOf(
  OcptFieldConflictCard card, [
  OcptConflictsState? state,
]) => card.mode == null
    ? null
    : OcptConflictGoToRequest(
        tableName: card.tableName,
        rowId: card.rowId,
        columnName: card.columnName,
        conflictId: card.id,
        mode: card.mode,
        steps: state?.fieldContext.placeOf(card.tableName, card.rowId)?.steps ?? const [],
      );

/// An open conflict card about a value or an object of any mode, wired to the workspace's
/// conflicts: its actions write the decision, and the edit action opens the dialog first.
///
/// [state] is the conflicts the card belongs to and [texts] the words read from it. A read-only
/// preview withholds every action that writes. [onGoToRequested], null where the object is
/// already in view, brings the object into view.
class OcptConflictFieldWiredCard extends StatelessWidget {
  /// The card to show.
  final OcptFieldConflictCard card;

  /// The conflicts the card is read from.
  final OcptConflictsState state;

  /// The words of the card, read from [state].
  final OcptConflictFieldTexts texts;

  /// Whether the card says where the conflict is, or only which field it is about.
  final bool showsLocation;

  /// Called with what to bring into view, or null to offer no such action.
  final ValueChanged<OcptConflictGoToRequest>? onGoToRequested;

  /// Called once an action was sent, for the surface hosting the card to close.
  final VoidCallback? onActed;

  /// Class constructor
  const OcptConflictFieldWiredCard({
    super.key,
    required this.card,
    required this.state,
    required this.texts,
    this.showsLocation = true,
    this.onGoToRequested,
    this.onActed,
  });

  /// Build the wired card as an [OcptConflictFieldCard] or an [OcptConflictDeletedCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isReadOnly = state.isReadOnly;
    String label(String deviceId) => ocptConflictDeviceLabel(tr, state, deviceId);
    // Where the object is is left out where the object is in view, but the field is always said.
    final place = showsLocation
        ? texts.placeLabel(card.tableName, card.rowId, card.columnName)
        : (card.isEditVersusDelete ? null : texts.fieldLabel(card.tableName, card.columnName));
    final request = ocptConflictGoToRequestOf(card, state);
    final onGoTo = onGoToRequested;
    final goTo = request == null || onGoTo == null ? null : () => onGoTo(request);

    if (card.isEditVersusDelete) {
      final head = card.head;
      final deleter = label(head.winnerDeviceId);
      final editor = label(head.loserDeviceId);

      final workPlaces = texts.workPlaces(head);
      final kind = ocptConflictKindNoun(tr, card.tableName);
      final gender = ocptConflictKindGender(card.tableName, kind);

      return OcptConflictDeletedCard(
        card: card,
        placeLabel: place,
        deviceLabel: label,
        sentence: head.loserDeviceId == state.ownDeviceId
            ? tr.conflictDeletedByOther(deleter, kind, gender)
            : head.winnerDeviceId == state.ownDeviceId
            ? tr.conflictDeletedByYou(editor, kind, gender)
            : tr.conflictDeletedByOthers(deleter, editor, kind, gender),
        editedLines: texts.editedLines(head),
        workSummary: texts.workSummary(
          head,
          who: editor,
          isOwn: head.loserDeviceId == state.ownDeviceId,
        ),
        workPlaces: workPlaces,
        workMoreCount: head.workRows.length - workPlaces.length,
        notes: [
          if (!ocptCanRestoreDeletedRow(card.tableName)) ...[
            tr.conflictDeletedSceneNote,
            if (head.workRows.any((row) => row.startsWith('shots/')))
              tr.conflictDeletedSceneShotsNote(
                tr.shotListOrphanSequenceTitle,
                ocptWorkspaceModeLabel(tr, OcptWorkspaceMode.shotList),
              ),
          ],
        ],
        // A scene cannot be brought back: its heading left the text, so only leaving it deleted
        // means something.
        onRestoreRequested: isReadOnly || !ocptCanRestoreDeletedRow(card.tableName)
            ? null
            : () => _resolve(context, OcptConflictChoice.restore),
        onLeaveDeletedRequested: isReadOnly
            ? null
            : () => _resolve(context, OcptConflictChoice.leaveDeleted),
        onGoToRequested: goTo,
      );
    }

    String valueText(Object? value) => texts.value(card.tableName, card.columnName, value);

    return OcptConflictFieldCard(
      card: card,
      placeLabel: place,
      deviceLabel: label,
      valueText: valueText,
      onKeepRequested: isReadOnly ? null : () => _resolve(context, OcptConflictChoice.keep),
      onTakeOtherRequested: isReadOnly || card.others.length != 1
          ? null
          : () => _resolve(context, OcptConflictChoice.takeOther, version: card.others.single),
      onTakeVersionRequested: isReadOnly
          ? null
          : (version) => _resolve(context, OcptConflictChoice.takeOther, version: version),
      onEditRequested: isReadOnly ? null : () => _edit(context, label, valueText, place),
      onGoToRequested: goTo,
    );
  }

  /// Send the decision [choice] about the card, taking the value [version] when it is given.
  void _resolve(BuildContext context, OcptConflictChoice choice, {OcptFieldVersion? version}) {
    ocptMaybeConflictsBloc(context)?.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: card,
        choice: choice,
        takenConflictId: version?.conflictId,
        takenDecisionId: version?.decisionId,
      ),
    );
    onActed?.call();
  }

  /// Ask for the result by hand, then send the decision when one was written.
  Future<void> _edit(
    BuildContext context,
    String Function(String deviceId) label,
    String Function(Object? value) valueText,
    String? place,
  ) async {
    final bloc = ocptMaybeConflictsBloc(context);
    // What is typed and not saved yet is written first, so that the value the dialog starts from
    // is the one the project holds.
    if (bloc != null && !await bloc.flushBeforeEdit()) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final edited = await OcptConflictFieldEditDialog.show(
      context,
      card: card,
      deviceLabel: label,
      valueText: valueText,
      placeLabel: place,
    );
    if (edited != null) {
      // Saved against the card as it stands now: a decision a peer made while the dialog was open
      // is the one this replaces.
      final latest = bloc?.state.fieldCards.where(card.isSameCardAs).firstOrNull ?? card;
      bloc?.add(
        OcptConflictsResolveFieldRequestedEvent(
          card: latest,
          choice: OcptConflictChoice.edit,
          editedValue: edited,
        ),
      );
      onActed?.call();
    }
  }
}
