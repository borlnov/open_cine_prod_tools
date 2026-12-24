// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_camera_body_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_lens_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_tag_chips.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The body of the on-set mode for the director of photography, who asks one question of a take:
/// is its picture good?
///
/// A take is judged camera by camera: one row each, with the opinion buttons of the camera and the
/// button noting something about it, which opens the notes sheet on the picture family with the
/// camera already known, and under it the line of what is mounted on the camera (its lens, its
/// card, its reel and the number of its file). Under them the notes on the picture, the state of
/// the cards, the photos of the shot, its floor plan, and the shot that follows. A shot with no
/// take yet says so and keeps what depends on no take. Whatever writes is withheld, not disabled,
/// under a read-only preview.
class OcptOnSetCinematographerBody extends StatelessWidget {
  /// The height of the floor plan, in logical pixels.
  static const double floorPlanHeight = 200;

  /// The height of the floor plan when the body is [isWide] and the picture has the room, in
  /// logical pixels.
  static const double wideFloorPlanHeight = 360;

  /// The width of the body from which a wide one is split in two halves around a floor plan, in
  /// logical pixels: under it, each half would be narrower than a phone.
  static const double splitFrom = 720;

  /// The mode's state.
  final OcptOnSetState state;

  /// The shot the body is about.
  final OcptShot shot;

  /// The take looked at, or null while the shot has none.
  final OcptTake? take;

  /// The number of the take after the one looked at, or null when the last one is looked at.
  final int? nextTakeNumber;

  /// Called to go to the take after the one looked at, or null to withhold the button.
  final VoidCallback? onNextRequested;

  /// Whether the body is the centre of the wide layout, whose floor plan is larger. From
  /// [splitFrom] on, a shot with a floor plan has it split in two halves: the cameras, the notes
  /// and the lines opening a sheet on the left, the storyboard strip and the floor plan on the
  /// right. Without a floor plan it stays one column, since half of it would be left all but empty.
  final bool isWide;

  /// Class constructor
  const OcptOnSetCinematographerBody({
    super.key,
    required this.state,
    required this.shot,
    required this.take,
    required this.nextTakeNumber,
    required this.onNextRequested,
    this.isWide = false,
  });

  /// Build the body as a scrolling [OcptOnSetRoleColumn].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final current = take;
    final following = ocptOnSetShotAfter(state.lines, shot.id);
    final sheet = state.floorPlanSheetOf(shot.id);
    final modeBloc = context.read<OcptOnSetBloc>();

    final cameras = current == null
        ? const <OcptRecordingDevice>[]
        : state.mediaForTake(current.id).camerasOf(current.id);
    final cameraBlocks = <Widget>[
      if (current == null)
        const OcptOnSetRoleNoTake()
      else ...[
        OcptOnSetRoleTitle(
          title: current.isMos
              ? tr.onSetRoleTakeWithoutSound(ocptOnSetRoleTakeTitle(tr, shot, current))
              : ocptOnSetRoleTakeTitle(tr, shot, current),
          nextTakeNumber: nextTakeNumber,
          onNextRequested: onNextRequested,
        ),
        for (final device in cameras)
          _OcptOnSetCameraRow(
            state: state,
            shot: shot,
            take: current,
            device: device,
            isLensGapShown: cameras.length == 1,
          ),
        if (cameras.isEmpty && !shot.isSoundOnly && !state.isReadOnly)
          OcptOnSetRoleRow(
            label: tr.onSetRoleNoCameraAdd,
            isDashed: true,
            onPressed: () => context.read<OcptOnSetMediaBloc>().add(
              OcptOnSetMediaSheetOpenedEvent(
                takeId: current.id,
                scope: OcptRecordingDeviceKind.camera,
              ),
            ),
          ),
        if (state.tagsOf(current.id).any((tag) => tag.family == OcptTakeTagFamily.image))
          OcptOnSetTakeTagChips(state: state, take: current, family: OcptTakeTagFamily.image),
      ],
      OcptOnSetCardsRoleRow(state: state, kind: OcptRecordingDeviceKind.camera),
    ];
    final pictureBlocks = <Widget>[
      OcptOnSetStoryboardStrip(state: state, shotId: shot.id),
      if (sheet != null)
        SizedBox(
          height: isWide ? wideFloorPlanHeight : floorPlanHeight,
          child: OcptOnSetFloorPlan(
            sheet: sheet,
            onTapped: () =>
                modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.floorPlan)),
          ),
        ),
    ];
    final lineBlocks = <Widget>[
      if (following != null)
        OcptOnSetRoleRow(
          label: tr.onSetRoleNextShot(_nextShotLabel(tr, following)),
          onPressed: () => context.read<OcptOnSetShotSheetBloc>().add(
            OcptOnSetShotSheetOpenedEvent(shotId: following.id),
          ),
        ),
    ];

    final column = OcptOnSetRoleColumn(
      children: [...cameraBlocks, ...pictureBlocks, ...lineBlocks],
    );
    if (!isWide || sheet == null) {
      return column;
    }

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < splitFrom
          ? column
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: OcptOnSetRoleColumn(children: [...cameraBlocks, ...lineBlocks])),
                Expanded(child: OcptOnSetRoleColumn(children: pictureBlocks)),
              ],
            ),
    );
  }

  /// Get the words naming [next] in the row going to it: its code, then its size or nature.
  String _nextShotLabel(Tr tr, OcptShot next) {
    final code = ocptShotCodeLabelOf(tr, next);
    final value = ocptShotSizeOrNatureOf(tr, next);

    return value.isEmpty ? code : "$code · $value";
  }
}

/// The part of one camera of the take: its opinion buttons and the button of its note, then the
/// line of what is mounted on it. On a row wide enough the line sits to the right of the opinions.
class _OcptOnSetCameraRow extends StatelessWidget {
  /// The width of the row from which the line of what is mounted sits beside the opinions rather
  /// than under them, in logical pixels.
  static const double _sideBySideWidth = 680;

  /// The widest the line of what is mounted gets beside the opinions, in logical pixels.
  static const double _stripMaxWidth = 360;

  /// The mode's state.
  final OcptOnSetState state;

  /// The shot of the take, whose planned lens the line proposes.
  final OcptShot shot;

  /// The take judged.
  final OcptTake take;

  /// The camera.
  final OcptRecordingDevice device;

  /// Whether the planned lens is told when a different one is mounted: the take has one camera.
  final bool isLensGapShown;

  /// Class constructor
  const _OcptOnSetCameraRow({
    required this.state,
    required this.shot,
    required this.take,
    required this.device,
    required this.isLensGapShown,
  });

  /// Build the part, with no gesture at all under a read-only preview.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final isReadOnly = state.isReadOnly;
    final media = state.mediaForTake(take.id);
    final line = media.lineOf(take.id, device.id);
    final reel = media.loadOf(line?.loadId);
    final card = state.tracksMediaOffload ? media.cardOf(reel?.cardId) : null;
    final mediaBloc = context.read<OcptOnSetMediaBloc>();
    final tagsBloc = context.read<OcptOnSetTagsBloc>();
    final opinions = OcptOnSetDeviceVerdictRow(
      kind: OcptRecordingDeviceKind.camera,
      label: device.label,
      opinion: line?.verdict ?? OcptTakeVerdict.undecided,
      onOpinionSelected: isReadOnly
          ? null
          : (verdict) => mediaBloc.add(
              OcptOnSetMediaVerdictSelectedEvent(
                takeId: take.id,
                deviceId: device.id,
                verdict: verdict,
              ),
            ),
      noteButton: isReadOnly
          ? null
          : Tooltip(
              message: tr.onSetRoleCameraNote(device.label),
              child: OutlinedButton(
                style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)).copyWith(
                  minimumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
                  maximumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                ),
                onPressed: () => tagsBloc.add(
                  OcptOnSetTagsOpenedEvent(
                    takeId: take.id,
                    family: OcptTakeTagFamily.image,
                    cameraId: device.id,
                  ),
                ),
                child: const Icon(Icons.add_comment_outlined),
              ),
            ),
    );
    final strip = OcptOnSetDeviceStrip(
      kind: OcptRecordingDeviceKind.camera,
      cameraBody: state.elementOf(line?.elementId),
      onCameraBodyRequested: isReadOnly
          ? null
          : () => ocptOnSetChooseCameraBody(
              context,
              state: state,
              takeId: take.id,
              deviceId: device.id,
            ),
      lens: line?.lens ?? '',
      plannedLens: shot.lens,
      isLensGapShown: isLensGapShown,
      cardLabel: card?.label,
      reelLabel: reel?.label,
      fileNumber: line?.fileNumber ?? '',
      isVerified: line?.isVerified ?? false,
      microphoneCount: 0,
      onLensRequested: isReadOnly ? null : () => _askLens(context, line?.lens ?? ''),
      onNumbersRequested: isReadOnly
          ? null
          : () => mediaBloc.add(
              OcptOnSetMediaSheetOpenedEvent(
                takeId: take.id,
                scope: OcptRecordingDeviceKind.camera,
              ),
            ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _sideBySideWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: metrics.gap,
            children: [opinions, strip],
          );
        }

        return Row(
          spacing: metrics.gap,
          children: [
            Expanded(child: opinions),
            SizedBox(width: math.min(_stripMaxWidth, constraints.maxWidth * 0.4), child: strip),
          ],
        );
      },
    );
  }

  /// Ask for the lens mounted on the camera, proposed the planned one while none is mounted, then
  /// tell the devices bloc; nothing is written before the dialog is confirmed.
  Future<void> _askLens(BuildContext context, String mounted) async {
    final mediaBloc = context.read<OcptOnSetMediaBloc>();
    final typed = await ocptOnSetAskLens(
      context,
      initialText: mounted.isEmpty ? shot.lens : mounted,
      knownLenses: state.knownLenses,
    );
    if (typed == null) {
      return;
    }

    mediaBloc.add(OcptOnSetMediaLensSetEvent(takeId: take.id, deviceId: device.id, lens: typed));
  }
}
