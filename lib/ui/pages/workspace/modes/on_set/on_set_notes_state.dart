// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The topic a new note starts on: the continuity of the script supervisor, the one role the mode
/// has today. The role of the device only ever picks this default, never what a note may be about.
const ocptOnSetScriptSupervisorTopic = OcptOnSetTopic.continuity;

/// The state of `OcptOnSetNotesBloc`: the character the continuity view is narrowed to, the sheet
/// of the note being written or edited, and the text typed in it that is not written yet.
class OcptOnSetNotesState extends BlocStateForMixin<OcptOnSetNotesState> {
  /// The id of the role the continuity view keeps the notes of, or null for all.
  final String? filterRoleId;

  /// Whether the sheet of a note is open.
  final bool isNoteSheetOpen;

  /// The id of the note being edited, or null when the sheet writes a new one.
  final String? editedNoteId;

  /// Whether the new note is about the whole sequence rather than the shot shown.
  final bool isWholeSequence;

  /// The topic of the new note.
  final OcptOnSetTopic topic;

  /// The id of the role the new note names, or null.
  final String? roleId;

  /// The text typed in the new note.
  final String body;

  /// The text typed in an edited note and not yet written, by the id of the note.
  final Map<String, String> pendingBodies;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetNotesState({
    required this.filterRoleId,
    required this.isNoteSheetOpen,
    required this.editedNoteId,
    required this.isWholeSequence,
    required this.topic,
    required this.roleId,
    required this.body,
    required this.pendingBodies,
    required this.hasWriteError,
  });

  /// Build the state of a bloc with nothing open.
  const OcptOnSetNotesState.init()
    : filterRoleId = null,
      isNoteSheetOpen = false,
      editedNoteId = null,
      isWholeSequence = false,
      topic = ocptOnSetScriptSupervisorTopic,
      roleId = null,
      body = "",
      pendingBodies = const {},
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetNotesState copyWith({
    String? filterRoleId,
    bool forceFilterRoleIdValue = false,
    bool? isNoteSheetOpen,
    String? editedNoteId,
    bool forceEditedNoteIdValue = false,
    bool? isWholeSequence,
    OcptOnSetTopic? topic,
    String? roleId,
    bool forceRoleIdValue = false,
    String? body,
    Map<String, String>? pendingBodies,
    bool? hasWriteError,
  }) => OcptOnSetNotesState(
    filterRoleId: forceFilterRoleIdValue ? filterRoleId : (filterRoleId ?? this.filterRoleId),
    isNoteSheetOpen: isNoteSheetOpen ?? this.isNoteSheetOpen,
    editedNoteId: forceEditedNoteIdValue ? editedNoteId : (editedNoteId ?? this.editedNoteId),
    isWholeSequence: isWholeSequence ?? this.isWholeSequence,
    topic: topic ?? this.topic,
    roleId: forceRoleIdValue ? roleId : (roleId ?? this.roleId),
    body: body ?? this.body,
    pendingBodies: pendingBodies ?? this.pendingBodies,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state narrowed to the character [roleId], or to none when it is null.
  OcptOnSetNotesState copyWithFilter({required String? roleId}) =>
      copyWith(filterRoleId: roleId, forceFilterRoleIdValue: true);

  /// Copy this state with the sheet writing a new note open, on the defaults.
  OcptOnSetNotesState copyWithNewNoteOpened() => copyWith(
    isNoteSheetOpen: true,
    forceEditedNoteIdValue: true,
    isWholeSequence: false,
    topic: ocptOnSetScriptSupervisorTopic,
    forceRoleIdValue: true,
    body: "",
  );

  /// Copy this state with the sheet editing the note [noteId] open.
  OcptOnSetNotesState copyWithNoteOpened({required String noteId}) =>
      copyWith(isNoteSheetOpen: true, editedNoteId: noteId);

  /// Copy this state with the sheet of a note closed.
  OcptOnSetNotesState copyWithNoteSheetClosed() =>
      copyWith(isNoteSheetOpen: false, forceEditedNoteIdValue: true);

  /// Copy this state with the new note's scope, topic, character or text changed.
  OcptOnSetNotesState copyWithDraft({
    bool? isWholeSequence,
    OcptOnSetTopic? topic,
    String? roleId,
    bool isRoleCleared = false,
    String? body,
  }) => copyWith(
    isWholeSequence: isWholeSequence,
    topic: topic,
    roleId: roleId,
    forceRoleIdValue: isRoleCleared || roleId != null,
    body: body,
  );

  /// Copy this state with the text typed and not yet written.
  OcptOnSetNotesState copyWithPending({required Map<String, String> pendingBodies}) =>
      copyWith(pendingBodies: pendingBodies);

  /// Copy this state as one whose write failed.
  OcptOnSetNotesState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetNotesState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    filterRoleId,
    isNoteSheetOpen,
    editedNoteId,
    isWholeSequence,
    topic,
    roleId,
    body,
    pendingBodies,
    hasWriteError,
  ];
}
