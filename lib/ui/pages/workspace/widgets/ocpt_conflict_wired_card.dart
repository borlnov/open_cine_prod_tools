// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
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
      onKeepRequested: isReadOnly
          ? null
          : () => unawaited(_resolve(context, OcptConflictChoice.keep)),
      onTakeOtherRequested: isReadOnly || !group.canTakeOther
          ? null
          : () => unawaited(_resolve(context, OcptConflictChoice.takeOther)),
      onEditRequested: isReadOnly || group.isFullText ? null : () => _edit(context, label),
      onGoToRequested: onGoToRequested,
    );
  }

  /// Send the decision [choice] about the card. Putting the other whole text in place of the
  /// screenplay replaces everything written since, so it is confirmed first.
  Future<void> _resolve(BuildContext context, OcptConflictChoice choice) async {
    final tr = Tr.of(context);
    final bloc = ocptMaybeConflictsBloc(context);
    if (group.isFullText && choice == OcptConflictChoice.takeOther) {
      final confirmed = await OcptConfirmDialog.show(
        context,
        title: tr.conflictTakeOtherWholeTitle,
        message: tr.conflictTakeOtherWholeMessage,
        cancelLabel: tr.conflictEditCancel,
        confirmLabel: tr.conflictTakeOtherWholeConfirm,
        isDestructive: false,
      );
      if (confirmed != true) {
        return;
      }
    }

    bloc?.add(OcptConflictsResolveRequestedEvent(group: group, choice: choice));
    onActed?.call();
  }

  /// Ask for the result by hand, then send the decision when one was written.
  Future<void> _edit(BuildContext context, String Function(String deviceId) label) async {
    final bloc = ocptMaybeConflictsBloc(context);
    final edited = await OcptConflictEditDialog.show(
      context,
      group: group,
      deviceLabel: label,
      locationLabel: ocptConflictLocationLabel(Tr.of(context), group),
    );
    if (edited != null) {
      bloc?.add(
        OcptConflictsResolveRequestedEvent(
          group: group,
          choice: OcptConflictChoice.edit,
          editedText: edited,
        ),
      );
      onActed?.call();
    }
  }
}
