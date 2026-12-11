// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// Get the name of each character the project's shots name, by role id: what a note naming a
/// character is read back with.
Map<String, String> ocptOnSetRoleNamesOf(OcptOnSetState state) {
  final names = <String, String>{};
  for (final list in state.shotLists) {
    for (final shot in list.shotsById.values) {
      for (var index = 0; index < shot.characterRoleIds.length; index++) {
        names.putIfAbsent(shot.characterRoleIds[index], () => shot.characters[index]);
      }
    }
  }

  return names;
}

/// The continuity sheet of the on-set mode, wired to the mode: it reads the notes of the sequence
/// of the shot shown, builds what the sheet lists and hands each gesture to the notes bloc.
///
/// Under a read-only preview the notes can be read but not touched: the rows are plain and the
/// "Note" button is absent.
class OcptOnSetContinuityPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetContinuityPanel({super.key, required this.state});

  /// Build the sheet of the sequence of the shot shown.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetNotesBloc, OcptOnSetNotesState>(
    builder: (context, notesState) {
      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetNotesBloc>();
      final allShotsBloc = context.read<OcptOnSetAllShotsBloc>();
      final shot = state.shownShot;
      final sequence = shot == null ? null : state.sequenceOfShot(shot.id);
      final names = ocptOnSetRoleNamesOf(state);
      final isWritable = !state.isReadOnly && shot != null && sequence != null;
      final notes = sequence == null
          ? const <OcptOnSetNote>[]
          : ocptOnSetNotesOfSequence(notes: state.notes, sequence: sequence);
      final characters = sequence == null
          ? const <OcptOnSetContinuityCharacter>[]
          : ocptOnSetSequenceCharacters(
              sequence: sequence,
              notes: notes,
              nameOfRole: (roleId) => names[roleId],
            );
      final groups = ocptOnSetContinuityGroups(notes: notes, roleId: notesState.filterRoleId);
      final emptyLine = sequence == null
          ? tr.onSetContinuityNoSequence
          : (groups.isEmpty ? tr.onSetContinuityEmpty : null);

      return OcptOnSetContinuitySheet(
        title: sequence == null
            ? tr.onSetContinuityAccess
            : tr.onSetContinuityTitle(sequence.displaySceneNumber),
        characters: characters,
        selectedRoleId: notesState.filterRoleId,
        sections: [
          for (final group in groups)
            (
              title: ocptOnSetTopicLabel(tr, group.topic),
              rows: [
                for (final note in group.notes)
                  (
                    id: note.id,
                    body: note.body,
                    shotCode: _shotCodeOf(tr, sequence, note.shotId),
                    character: note.roleId == null ? null : names[note.roleId],
                  ),
              ],
            ),
        ],
        emptyLine: emptyLine,
        onFilterChanged: (roleId) => bloc.add(OcptOnSetNotesFilterChangedEvent(roleId: roleId)),
        onNoteTapped: isWritable
            ? (noteId) => bloc.add(OcptOnSetNoteSheetOpenedEvent(noteId: noteId))
            : null,
        onNoteRequested: isWritable ? () => bloc.add(const OcptOnSetNoteSheetOpenedEvent()) : null,
        onAllShotsRequested: () => allShotsBloc.add(const OcptOnSetAllShotsOpenedEvent()),
        onClosed: () => bloc.add(const OcptOnSetNotesClosedEvent()),
      );
    },
  );

  /// Get the code of the shot [shotId] of [sequence], or null for a note about the sequence.
  String? _shotCodeOf(Tr tr, OcptSceneShotSequence? sequence, String? shotId) {
    if (sequence == null || shotId == null) {
      return null;
    }

    for (final shot in sequence.shots) {
      if (shot.id == shotId) {
        return ocptShotCodeLabelOf(tr, shot);
      }
    }

    return null;
  }
}
