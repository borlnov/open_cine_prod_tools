// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_draft_guard.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_sheet.dart';

/// The sheet saying what a photo just taken or imported shows, wired to the mode: it reads the
/// sequence of the shot shown and hands each gesture to the photos bloc.
class OcptOnSetPhotoPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetPhotoPanel({super.key, required this.state});

  /// Build the sheet of the photo the photos bloc holds.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
    builder: (context, photosState) {
      if (!photosState.isSheetOpen) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetPhotosBloc>();
      final shot = state.shownShot;
      final sequence = shot == null ? null : state.sequenceOfShot(shot.id);
      final names = ocptOnSetRoleNamesOf(state);
      final rank = shot == null || sequence == null ? null : ocptOnSetShotRankIn(sequence, shot.id);
      final shotSegmentLabel = shot == null || sequence == null
          ? null
          : (rank == null
                ? tr.onSetNoteScopeShotPlain
                : tr.onSetNoteScopeShot(rank, sequence.imageShots.length));

      return OcptOnSetPhotoSheet(
        previewBytes: photosState.draft?.thumbnailBytes,
        shotSegmentLabel: shotSegmentLabel,
        isWholeSequence: photosState.isWholeSequence,
        topic: photosState.topic,
        characters: sequence == null
            ? const []
            : ocptOnSetSequenceCharacters(
                sequence: sequence,
                notes: ocptOnSetNotesOfSequence(notes: state.notes, sequence: sequence),
                photos: ocptOnSetPhotosOfSequence(photos: state.photos, sequence: sequence),
                nameOfRole: (roleId) => names[roleId],
              ),
        roleId: photosState.roleId,
        initialCaption: photosState.caption,
        onScopeChanged: (isWholeSequence) =>
            bloc.add(OcptOnSetPhotoScopeChangedEvent(isWholeSequence: isWholeSequence)),
        onTopicChanged: (topic) => bloc.add(OcptOnSetPhotoTopicChangedEvent(topic: topic)),
        onRoleChanged: (roleId) => bloc.add(OcptOnSetPhotoRoleChangedEvent(roleId: roleId)),
        onCaptionChanged: (caption) =>
            bloc.add(OcptOnSetPhotoCaptionChangedEvent(caption: caption)),
        onSaved: () => bloc.add(const OcptOnSetPhotoSavedEvent()),
        onClosed: () => unawaited(
          ocptOnSetLeaveAfterAsking(
            context,
            state,
            () => bloc.add(const OcptOnSetPhotoSheetClosedEvent()),
          ),
        ),
      );
    },
  );
}
