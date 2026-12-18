// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The events of `OcptOnSetNotesBloc`: what is done to the continuity notes of a sequence.
sealed class OcptOnSetNotesEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetNotesEvent();
}

/// Open the continuity view, about the sequence of the shot shown.
class OcptOnSetNotesOpenedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNotesOpenedEvent();
}

/// Close the continuity view, and the sheet of a note with it.
class OcptOnSetNotesClosedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNotesClosedEvent();
}

/// Keep, in the continuity view, the notes naming the character [roleId], or every note when it is
/// null.
class OcptOnSetNotesFilterChangedEvent extends OcptOnSetNotesEvent {
  /// The id of the role to keep, or null for all.
  final String? roleId;

  /// Class constructor
  const OcptOnSetNotesFilterChangedEvent({required this.roleId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, roleId];
}

/// Open the sheet of a note: the note [noteId] to edit, or a new note when it is null.
class OcptOnSetNoteSheetOpenedEvent extends OcptOnSetNotesEvent {
  /// The id of the note to edit, or null to write a new one.
  final String? noteId;

  /// Class constructor
  const OcptOnSetNoteSheetOpenedEvent({this.noteId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, noteId];
}

/// Close the sheet of a note and go back to the continuity view, writing what was typed.
class OcptOnSetNoteSheetClosedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNoteSheetClosedEvent();
}

/// Say whether the note is about the whole sequence ([isWholeSequence]) or about the shot shown.
class OcptOnSetNoteScopeChangedEvent extends OcptOnSetNotesEvent {
  /// Whether the note is about the whole sequence.
  final bool isWholeSequence;

  /// Class constructor
  const OcptOnSetNoteScopeChangedEvent({required this.isWholeSequence});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isWholeSequence];
}

/// Choose the topic of the note.
class OcptOnSetNoteTopicChangedEvent extends OcptOnSetNotesEvent {
  /// The topic chosen.
  final OcptOnSetTopic topic;

  /// Class constructor
  const OcptOnSetNoteTopicChangedEvent({required this.topic});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, topic];
}

/// Choose the character the note is about, or none when [roleId] is null.
class OcptOnSetNoteRoleChangedEvent extends OcptOnSetNotesEvent {
  /// The id of the role chosen, or null.
  final String? roleId;

  /// Class constructor
  const OcptOnSetNoteRoleChangedEvent({required this.roleId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, roleId];
}

/// Keep the text typed in the note, written once the typing pauses for a note being edited.
class OcptOnSetNoteBodyChangedEvent extends OcptOnSetNotesEvent {
  /// The text typed.
  final String body;

  /// Class constructor
  const OcptOnSetNoteBodyChangedEvent({required this.body});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, body];
}

/// Write the text typed and not yet written.
class OcptOnSetNotesFlushRequestedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNotesFlushRequestedEvent();
}

/// Write the new note as it stands in the sheet, then go back to the continuity view.
class OcptOnSetNoteSavedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNoteSavedEvent();
}

/// Take the note [noteId] off, once the person confirmed.
class OcptOnSetNoteRemovedEvent extends OcptOnSetNotesEvent {
  /// The id of the note.
  final String noteId;

  /// Class constructor
  const OcptOnSetNoteRemovedEvent({required this.noteId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, noteId];
}

/// Tell that the write error was shown.
class OcptOnSetNotesWriteErrorDismissedEvent extends OcptOnSetNotesEvent {
  /// Class constructor
  const OcptOnSetNotesWriteErrorDismissedEvent();
}
