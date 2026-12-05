// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

/// The events of the conflicts bloc.
sealed class OcptConflictsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptConflictsEvent();
}

/// Request to read the conflicts, the device names and the read-only state again, [announce]
/// telling whether the conflicts that arrived since the last read are to be announced.
class OcptConflictsReloadRequestedEvent extends OcptConflictsEvent {
  /// Whether the new conflicts of the read are announced to the person.
  final bool announce;

  /// Whether the read is skipped when the project holds nothing different, as far as the
  /// conflicts go, from what the last read found: what a save of a value no conflict is about, or
  /// a sync of rows no conflict is about, leaves.
  final bool skipIfUnchanged;

  /// Class constructor
  const OcptConflictsReloadRequestedEvent({this.announce = false, this.skipIfUnchanged = false});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, announce, skipIfUnchanged];
}

/// Request to open or close the section of the journal of what was overwritten automatically: the
/// places of its entries are read when it opens, and not before.
class OcptConflictsJournalToggledEvent extends OcptConflictsEvent {
  /// Whether the section is opened, rather than closed.
  final bool isExpanded;

  /// Class constructor
  const OcptConflictsJournalToggledEvent({required this.isExpanded});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, isExpanded];
}

/// Request to choose whether the panel shows the conflicts of every mode.
class OcptConflictsScopeSelectedEvent extends OcptConflictsEvent {
  /// Whether every mode is shown, rather than the active one.
  final bool isAllModes;

  /// Class constructor
  const OcptConflictsScopeSelectedEvent({required this.isAllModes});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, isAllModes];
}

/// Request to decide what becomes of [group].
class OcptConflictsResolveRequestedEvent extends OcptConflictsEvent {
  /// The card the decision is about.
  final OcptConflictGroup group;

  /// What is decided.
  final OcptConflictChoice choice;

  /// The result composed by hand, for an edit.
  final String? editedText;

  /// The candidate of a reopened conflict a "take" puts in the text, or null.
  final String? takenDecisionId;

  /// Whether the person already confirmed a decision that asks for it (putting the other whole
  /// text in place of the screenplay): without it the bloc asks the page to confirm first.
  final bool isConfirmed;

  /// Class constructor
  const OcptConflictsResolveRequestedEvent({
    required this.group,
    required this.choice,
    this.editedText,
    this.takenDecisionId,
    this.isConfirmed = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    ...super.props,
    group,
    choice,
    editedText,
    takenDecisionId,
    isConfirmed,
  ];
}

/// Request to decide what becomes of [card], a value or an object of a mode.
class OcptConflictsResolveFieldRequestedEvent extends OcptConflictsEvent {
  /// The card the decision is about.
  final OcptFieldConflictCard card;

  /// What is decided.
  final OcptConflictChoice choice;

  /// The raw value composed by hand, for an edit.
  final Object? editedValue;

  /// The id of the row whose lost value a "take" puts in place, or null for the newest open one.
  final String? takenConflictId;

  /// The decision of a reopened conflict whose outcome a "take" puts in place, or null.
  final String? takenDecisionId;

  /// Class constructor
  const OcptConflictsResolveFieldRequestedEvent({
    required this.card,
    required this.choice,
    this.editedValue,
    this.takenConflictId,
    this.takenDecisionId,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    ...super.props,
    card,
    choice,
    editedValue,
    takenConflictId,
    takenDecisionId,
  ];
}

/// Request to take back the value an entry of the journal of what was overwritten automatically
/// replaced: an ordinary edit, which the others will see as one.
class OcptConflictsTakeBackRequestedEvent extends OcptConflictsEvent {
  /// The entry of the journal.
  final OcptFieldConflict entry;

  /// Class constructor
  const OcptConflictsTakeBackRequestedEvent({required this.entry});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, entry];
}

/// Notification that the page has taken the pending confirmation request in hand.
class OcptConflictsConfirmationConsumedEvent extends OcptConflictsEvent {
  /// Class constructor
  const OcptConflictsConfirmationConsumedEvent();
}

/// Notification that what the modes hold unsaved could not be written before a dialog about a
/// conflict opened: the person is told, as of a decision that failed.
class OcptConflictsFlushFailedEvent extends OcptConflictsEvent {
  /// Class constructor
  const OcptConflictsFlushFailedEvent();
}

/// Notification that the person has been told of the pending notice.
class OcptConflictsNoticeConsumedEvent extends OcptConflictsEvent {
  /// Class constructor
  const OcptConflictsNoticeConsumedEvent();
}

/// Request to open the `Conflicts` tab in the active mode.
class OcptConflictsTabRequestedEvent extends OcptConflictsEvent {
  /// Class constructor
  const OcptConflictsTabRequestedEvent();
}
