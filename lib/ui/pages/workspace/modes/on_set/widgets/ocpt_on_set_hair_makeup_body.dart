// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_caption.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_tile.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';

/// The topics of the photos the department reads beside a character.
const _ocptOnSetHairMakeUpTopics = {OcptOnSetTopic.costume, OcptOnSetTopic.hairMakeUp};

/// How wide the photo beside a character is, in logical pixels.
const double _ocptOnSetCharacterPhotoWidth = 96;

/// The body of the on-set mode for the costume, hair and make-up department, who ask what each
/// character of the sequence being shot and of the next ones wears and how they are made up.
///
/// Two segments: what the breakdown plans for the sequence being shot, first and marked as the
/// current one, and for the one that follows it and the one after, character by character (the
/// costumes and the make-up, with the latest continuity photo of the character beside them), and
/// the continuity notes and photos of the costume and the hair and make-up. The body only reads:
/// the segment is a choice of the view, never written.
class OcptOnSetHairMakeUpBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the two segments are offered, which is not the case where the continuity sits in a
  /// column of its own and the body only ever holds what to prepare.
  final bool hasSegments;

  /// Class constructor
  const OcptOnSetHairMakeUpBody({super.key, required this.state, this.hasSegments = true});

  /// Build the segments over the segment chosen, or what to prepare alone.
  @override
  Widget build(BuildContext context) {
    if (!hasSegments) {
      return _OcptOnSetHairMakeUpPrepare(state: state);
    }

    return Column(
      children: [
        OcptOnSetPrepSegments(
          segment: state.prepSegment,
          onSelected: (segment) => context.read<OcptOnSetBloc>().add(
            OcptOnSetPrepSegmentSelectedEvent(segment: segment),
          ),
        ),
        Expanded(
          child: switch (state.prepSegment) {
            OcptOnSetPrepSegment.prepare => _OcptOnSetHairMakeUpPrepare(state: state),
            OcptOnSetPrepSegment.continuity => OcptOnSetContinuityPanel(
              state: state,
              topics: ocptOnSetTopicsOf(OcptOnSetRole.hairMakeUpCostume),
              isEmbedded: true,
            ),
          },
        ),
      ],
    );
  }
}

/// What the sequence being shot and the next ones ask of the department, sequence by sequence then
/// character by character.
class _OcptOnSetHairMakeUpPrepare extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetHairMakeUpPrepare({required this.state});

  /// Build the sequences, or the line saying none follows.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final prep = state.prep;

    return BlocBuilder<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
      builder: (context, photosState) => OcptOnSetRoleColumn(
        children: [
          if (prep.current != null)
            _OcptOnSetHairMakeUpSequence(
              sequence: prep.current!,
              isCurrent: true,
              state: state,
              photosState: photosState,
              latestPhotoOf: _latestPhotoOf,
            ),
          if (prep.sequences.isEmpty) OcptOnSetPrepEmptyLine(text: tr.onSetPrepNoSequence),
          for (final sequence in prep.sequences)
            _OcptOnSetHairMakeUpSequence(
              sequence: sequence,
              isCurrent: false,
              state: state,
              photosState: photosState,
              latestPhotoOf: _latestPhotoOf,
            ),
          SizedBox(height: OcptOnSetMetrics.of(context).gap),
        ],
      ),
    );
  }

  /// Get the latest photo of the costume or of the hair and make-up that names the role [roleId],
  /// or null when none does.
  OcptOnSetPhoto? _latestPhotoOf(String roleId) {
    OcptOnSetPhoto? latest;
    for (final photo in state.photos) {
      if (photo.roleId == roleId &&
          _ocptOnSetHairMakeUpTopics.contains(photo.topic) &&
          (latest == null || !photo.addedAt.isBefore(latest.addedAt))) {
        latest = photo;
      }
    }

    return latest;
  }
}

/// One sequence of the prep: its title, then its characters and what they wear, or the line saying
/// the breakdown holds nothing for it.
class _OcptOnSetHairMakeUpSequence extends StatelessWidget {
  /// The sequence.
  final OcptOnSetPrepSequence sequence;

  /// Whether the sequence is the one of the current shot.
  final bool isCurrent;

  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the photos, which says where each photo's files stand.
  final OcptOnSetPhotosState photosState;

  /// Get the latest photo of a character, or null.
  final OcptOnSetPhoto? Function(String roleId) latestPhotoOf;

  /// Class constructor
  const _OcptOnSetHairMakeUpSequence({
    required this.sequence,
    required this.isCurrent,
    required this.state,
    required this.photosState,
    required this.latestPhotoOf,
  });

  /// Build the title and the characters.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: OcptOnSetMetrics.of(context).gap,
      children: [
        OcptOnSetPrepSequenceTitle(sequence: sequence, isCurrent: isCurrent),
        if (sequence.characters.every((character) => character.items.isEmpty) &&
            sequence.unassignedItems.isEmpty)
          OcptOnSetPrepEmptyLine(text: tr.onSetPrepNoBreakdown)
        else ...[
          for (final character in sequence.characters)
            _OcptOnSetCharacterRow(
              character: character,
              photo: latestPhotoOf(character.roleId),
              photosState: photosState,
              state: state,
            ),
          if (sequence.unassignedItems.isNotEmpty) ...[
            Text(tr.onSetPrepWithoutCharacter, style: Theme.of(context).textTheme.titleSmall),
            for (final item in sequence.unassignedItems) OcptOnSetPrepItemRow(item: item),
          ],
        ],
      ],
    );
  }
}

/// A character of a sequence of the prep: its name and what it wears, with its latest photo beside.
class _OcptOnSetCharacterRow extends StatelessWidget {
  /// The character and its costume and make-up.
  final OcptOnSetPrepCharacter character;

  /// The latest photo of the character, or null while there is none.
  final OcptOnSetPhoto? photo;

  /// The state of the photos, which says where each photo's files stand.
  final OcptOnSetPhotosState photosState;

  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetCharacterRow({
    required this.character,
    required this.photo,
    required this.photosState,
    required this.state,
  });

  /// Build the name and the elements, then the photo.
  @override
  Widget build(BuildContext context) {
    final current = photo;
    final transfer = current == null ? null : photosState.transfers.entryOf(current.id);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: OcptOnSetMetrics.of(context).gap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: OcptOnSetMetrics.of(context).gap,
            children: [
              Text(character.name, style: Theme.of(context).textTheme.titleSmall),
              for (final item in character.items) OcptOnSetPrepItemRow(item: item),
            ],
          ),
        ),
        if (current != null && transfer != null)
          SizedBox(
            width: _ocptOnSetCharacterPhotoWidth,
            child: OcptOnSetPhotoTile(
              photo: (
                id: current.id,
                caption: ocptOnSetPhotoCaption(label: current.label),
                thumbnailPath: ocptAssetLocalPathOf(state.projectFilePath, current.thumbnailPath),
                transfer: transfer.state,
                deviceName: transfer.deviceName,
              ),
              onTapped: (photoId) => context.read<OcptOnSetPhotosBloc>().add(
                OcptOnSetPhotoViewerOpenedEvent(photoId: photoId),
              ),
            ),
          ),
      ],
    );
  }
}
