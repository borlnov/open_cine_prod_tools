// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_device_label.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Get how the device [deviceId] is shown in the conflicts of [state]: "You" for this one, the name
/// its person gave it, or its presence label.
String ocptConflictDeviceLabel(Tr tr, OcptConflictsState state, String deviceId) =>
    deviceId == state.ownDeviceId
    ? tr.conflictYouLabel
    : ocptDeviceLabel(deviceId: deviceId, names: state.deviceNames);

/// Get where the conflict [group] is, as the card's header says it.
String ocptConflictLocationLabel(Tr tr, OcptConflictGroup group) {
  final place = group.isFullText
      ? tr.conflictsLocationScreenplayWholeText
      : group.sceneNumber == 0
      ? tr.conflictsLocationScreenplayPassageNoScene
      : tr.conflictsLocationScreenplayPassage(group.sceneNumber);
  final episode = group.episodeName;

  return episode == null || episode.isEmpty ? place : '$episode › $place';
}

/// An open conflict's card wired to the workspace's conflicts: its actions write the decision, the
/// edit action opens the dialog first.
///
/// [state] is the conflicts the card belongs to. A read-only preview withholds every action that
/// writes, and "take the other" is withheld when the passage that stayed cannot be found any more.
/// [onGoToRequested], null where the passage is already in view, scrolls to it.
class OcptConflictWiredCard extends StatelessWidget {
  /// The card to show.
  final OcptConflictGroup group;

  /// The conflicts the card is read from.
  final OcptConflictsState state;

  /// Whether the card says where the conflict is.
  final bool showsLocation;

  /// Called to scroll to the passage, or null to offer no such action.
  final VoidCallback? onGoToRequested;

  /// What the version that stayed is called, or null for the usual `Kept`.
  final String? keptLabel;

  /// Called just before a dialog opens over the card, for a popover to get out of its way: an
  /// overlay above a dialog would swallow the first click.
  final VoidCallback? onDialogOpening;

  /// Called once a dialog opened over the card closed without an action, for the surface that
  /// hid out of its way to come back.
  final VoidCallback? onDialogClosed;

  /// Called once an action was sent, for the surface hosting the card (a popover) to close.
  final VoidCallback? onActed;

  /// Class constructor
  const OcptConflictWiredCard({
    super.key,
    required this.group,
    required this.state,
    this.showsLocation = true,
    this.onGoToRequested,
    this.keptLabel,
    this.onActed,
    this.onDialogOpening,
    this.onDialogClosed,
  });

  /// Build the wired card as an [OcptConflictCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isReadOnly = state.isReadOnly;
    String label(String deviceId) => ocptConflictDeviceLabel(tr, state, deviceId);

    return OcptConflictCard(
      group: group,
      deviceLabel: label,
      locationLabel: showsLocation ? ocptConflictLocationLabel(tr, group) : null,
      keptLabel: keptLabel,
      onKeepRequested: isReadOnly || !group.isPresentKnown
          ? null
          : () => unawaited(_resolve(context, OcptConflictChoice.keep)),
      onTakeOtherRequested:
          isReadOnly || !group.canTakeOther || group.verdict.phase != OcptConflictPhase.open
          ? null
          : () => unawaited(_resolve(context, OcptConflictChoice.takeOther)),
      onTakeCandidateRequested: isReadOnly || !group.canTakeOther || group.others.isEmpty
          ? null
          : (id) => unawaited(_resolve(context, OcptConflictChoice.takeOther, takenId: id)),
      onEditRequested: isReadOnly || group.isFullText ? null : () => _edit(context, label),
      onGoToRequested: onGoToRequested,
    );
  }

  /// Send the decision [choice] about the card. Putting the other whole text in place of the
  /// screenplay replaces everything written since, so it is confirmed first.
  Future<void> _resolve(BuildContext context, OcptConflictChoice choice, {String? takenId}) async {
    final tr = Tr.of(context);
    final bloc = ocptMaybeConflictsBloc(context);
    if (group.isFullText && choice == OcptConflictChoice.takeOther) {
      onDialogOpening?.call();
      final confirmed = await OcptConfirmDialog.show(
        context,
        title: tr.conflictTakeOtherWholeTitle,
        message: tr.conflictTakeOtherWholeMessage,
        cancelLabel: tr.conflictEditCancel,
        confirmLabel: tr.conflictTakeOtherWholeConfirm,
        isDestructive: false,
      );
      if (confirmed != true) {
        onDialogClosed?.call();

        return;
      }
    }

    bloc?.add(
      OcptConflictsResolveRequestedEvent(group: group, choice: choice, takenDecisionId: takenId),
    );
    onActed?.call();
  }

  /// Ask for the result by hand, then send the decision when one was written.
  Future<void> _edit(BuildContext context, String Function(String deviceId) label) async {
    final bloc = ocptMaybeConflictsBloc(context);
    onDialogOpening?.call();
    final edited = await OcptConflictEditDialog.show(
      context,
      group: group,
      deviceLabel: label,
      locationLabel: ocptConflictLocationLabel(Tr.of(context), group),
    );
    if (edited != null) {
      // Saved against the card as it stands now: a decision a peer made while the dialog was open
      // is the one this replaces, and the text it left is the one that is changed.
      final latest = bloc?.state.groups.where((card) => card.id == group.id).firstOrNull ?? group;
      bloc?.add(
        OcptConflictsResolveRequestedEvent(
          group: latest,
          choice: OcptConflictChoice.edit,
          editedText: edited,
        ),
      );
      onActed?.call();
    } else {
      onDialogClosed?.call();
    }
  }
}
