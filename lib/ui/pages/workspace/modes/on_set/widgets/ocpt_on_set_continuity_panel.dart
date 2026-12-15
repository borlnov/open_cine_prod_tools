// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_caption.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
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
/// "Photo" and "Note" buttons are absent. A photo can still be looked at.
///
/// With [topics] only the notes and photos of those topics are listed, and an [isEmbedded] panel is
/// drawn inside the body of a role, with no header and no footer. A [isClosable] false panel is a
/// column of the mode: it keeps its header and its footer, but has no close button.
class OcptOnSetContinuityPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The topics the notes and the photos are narrowed to, or null for all of them.
  final Set<OcptOnSetTopic>? topics;

  /// Whether the panel sits in the body of a role rather than over it.
  final bool isEmbedded;

  /// Whether the panel shows a close button, which a column of the mode never does.
  final bool isClosable;

  /// Class constructor
  const OcptOnSetContinuityPanel({
    super.key,
    required this.state,
    this.topics,
    this.isEmbedded = false,
    this.isClosable = true,
  });

  /// Build the sheet of the sequence of the shot shown.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
    builder: (context, photosState) => BlocBuilder<OcptOnSetNotesBloc, OcptOnSetNotesState>(
      builder: (context, notesState) {
        final tr = Tr.of(context);
        final bloc = context.read<OcptOnSetNotesBloc>();
        final allShotsBloc = context.read<OcptOnSetAllShotsBloc>();
        final photosBloc = context.read<OcptOnSetPhotosBloc>();
        final shot = state.shownShot;
        final sequence = shot == null ? null : state.sequenceOfShot(shot.id);
        final names = ocptOnSetRoleNamesOf(state);
        final isWritable = !state.isReadOnly && shot != null && sequence != null;
        final notes = sequence == null
            ? const <OcptOnSetNote>[]
            : ocptOnSetNotesOfSequence(notes: state.notes, sequence: sequence);
        final photos = sequence == null
            ? const <OcptOnSetPhoto>[]
            : ocptOnSetPhotosOfSequence(
                photos: state.photos,
                sequence: sequence,
                takeShotIds: _takeShotIdsOf(state),
              );
        final characters = sequence == null
            ? const <OcptOnSetContinuityCharacter>[]
            : ocptOnSetSequenceCharacters(
                sequence: sequence,
                notes: notes,
                photos: photos,
                nameOfRole: (roleId) => names[roleId],
              );
        final groups = [
          for (final group in ocptOnSetContinuityGroups(
            notes: notes,
            photos: photos,
            roleId: notesState.filterRoleId,
          ))
            if (topics == null || topics!.contains(group.topic)) group,
        ];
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
                photos: [
                  for (final photo in group.photos)
                    (
                      id: photo.id,
                      caption: ocptOnSetPhotoCaption(
                        characterName: photo.roleId == null ? null : names[photo.roleId],
                        subject: _photoSubjectOf(tr, sequence, photo),
                        label: photo.label,
                      ),
                      thumbnailPath: ocptAssetLocalPathOf(
                        state.projectFilePath,
                        photo.thumbnailPath,
                      ),
                      transfer: photosState.transfers.entryOf(photo.id).state,
                      deviceName: photosState.transfers.entryOf(photo.id).deviceName,
                    ),
                ],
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
          isEmbedded: isEmbedded,
          isRelayWithoutPhotos: photosState.transfers.isRelayWithoutBlobs,
          onFilterChanged: (roleId) => bloc.add(OcptOnSetNotesFilterChangedEvent(roleId: roleId)),
          onNoteTapped: isWritable
              ? (noteId) => bloc.add(OcptOnSetNoteSheetOpenedEvent(noteId: noteId))
              : null,
          onNoteRequested: isWritable
              ? () => bloc.add(const OcptOnSetNoteSheetOpenedEvent())
              : null,
          onPhotoTapped: (photoId) =>
              photosBloc.add(OcptOnSetPhotoViewerOpenedEvent(photoId: photoId)),
          onPhotoRequested: isWritable
              ? () => photosBloc.add(const OcptOnSetPhotoRequestedEvent())
              : null,
          onAllShotsRequested: () => allShotsBloc.add(const OcptOnSetAllShotsOpenedEvent()),
          onClosed: isClosable ? () => bloc.add(const OcptOnSetNotesClosedEvent()) : null,
        );
      },
    ),
  );

  /// Get the shot each take of the project belongs to, by the id of the take: what a photo about a
  /// take is placed in its sequence by.
  Map<String, String> _takeShotIdsOf(OcptOnSetState state) => {
    for (final takes in state.takesByShotId.entries)
      for (final take in takes.value) take.id: takes.key,
  };

  /// Get what a photo is about, for its caption: the code of its shot, or its sequence.
  String? _photoSubjectOf(Tr tr, OcptSceneShotSequence? sequence, OcptOnSetPhoto photo) {
    if (sequence == null) {
      return null;
    }

    return photo.shotId != null
        ? _shotCodeOf(tr, sequence, photo.shotId)
        : tr.onSetPhotoSequenceSubject(sequence.displaySceneNumber);
  }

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
