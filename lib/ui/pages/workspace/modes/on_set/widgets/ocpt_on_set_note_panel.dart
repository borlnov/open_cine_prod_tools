// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_note_suggestions.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_draft_guard.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The sheet of a continuity note, wired to the mode: a new note, or the one the notes bloc has
/// open for editing.
///
/// Deleting a note is irreversible for the crew, so the question is asked here, through
/// `OcptConfirmDialog`, before the bloc is told: the sheet itself only asks.
class OcptOnSetNotePanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetNotePanel({super.key, required this.state});

  /// Build the sheet of the note the notes bloc has open.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetNotesBloc, OcptOnSetNotesState>(
    builder: (context, notesState) {
      if (!notesState.isNoteSheetOpen) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetNotesBloc>();
      final noteId = notesState.editedNoteId;
      OcptOnSetNote? note;
      for (final candidate in state.notes) {
        if (candidate.id == noteId) {
          note = candidate;
        }
      }
      if (noteId != null && note == null) {
        return const SizedBox.shrink();
      }

      final shot = state.shownShot;
      final sequence = shot == null ? null : state.sequenceOfShot(shot.id);
      final names = ocptOnSetRoleNamesOf(state);
      // A note about another shot of the sequence speaks of that shot, not of the one shown.
      final segmentShotId = note?.shotId ?? shot?.id;
      final rank = segmentShotId == null || sequence == null
          ? null
          : ocptOnSetShotRankIn(sequence, segmentShotId);
      final shotSegmentLabel = shot == null || sequence == null
          ? null
          : (rank == null
                ? tr.onSetNoteScopeShotPlain
                : tr.onSetNoteScopeShot(rank, sequence.imageShots.length));

      return OcptOnSetNoteSheet(
        key: ValueKey(noteId ?? "new"),
        title: note == null ? tr.onSetNoteSheetNewTitle : tr.onSetNoteSheetEditTitle,
        shotSegmentLabel: shotSegmentLabel,
        isWholeSequence: note == null ? notesState.isWholeSequence : note.shotId == null,
        topic: note?.topic ?? notesState.topic,
        characters: sequence == null
            ? const []
            : ocptOnSetSequenceCharacters(
                sequence: sequence,
                notes: ocptOnSetNotesOfSequence(notes: state.notes, sequence: sequence),
                nameOfRole: (roleId) => names[roleId],
              ),
        roleId: note == null ? notesState.roleId : note.roleId,
        initialBody: note == null
            ? notesState.body
            : (notesState.pendingBodies[noteId] ?? note.body),
        isEditing: note != null,
        proposalsFor: (query) => ocptSearchOnSetNoteTexts(query: query, liveNotes: state.notes),
        onScopeChanged: (isWholeSequence) =>
            bloc.add(OcptOnSetNoteScopeChangedEvent(isWholeSequence: isWholeSequence)),
        onTopicChanged: (topic) => bloc.add(OcptOnSetNoteTopicChangedEvent(topic: topic)),
        onRoleChanged: (roleId) => bloc.add(OcptOnSetNoteRoleChangedEvent(roleId: roleId)),
        onBodyChanged: (body) => bloc.add(OcptOnSetNoteBodyChangedEvent(body: body)),
        onSaved: () => bloc.add(const OcptOnSetNoteSavedEvent()),
        onDeleteRequested: note == null || state.isReadOnly
            ? null
            : () => _requestDeletion(context, note!.id, bloc),
        onClosed: () => unawaited(
          ocptOnSetLeaveAfterAsking(
            context,
            state,
            () => bloc.add(const OcptOnSetNoteSheetClosedEvent()),
          ),
        ),
      );
    },
  );

  /// Ask `OcptConfirmDialog` whether the note [noteId] really is to be deleted, then tell the
  /// notes bloc.
  Future<void> _requestDeletion(
    BuildContext context,
    String noteId,
    OcptOnSetNotesBloc bloc,
  ) async {
    final tr = Tr.of(context);
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetDeleteNoteTitle,
      message: tr.onSetDeleteNoteMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetDeleteNoteAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetNoteRemovedEvent(noteId: noteId));
  }
}
