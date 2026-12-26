// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_aspect_ratio.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_missing_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

/// The strip of the storyboard panels of a shot, in their order: the frame of the shot each, with
/// its marks, 96 logical pixels high, side by side in one horizontal scroll. Tapping one opens it
/// full screen.
///
/// A shot with no panel draws nothing, and a panel whose file is missing draws an empty frame.
class OcptOnSetStoryboardStrip extends StatelessWidget {
  /// The height of the strip, in logical pixels.
  static const double height = 96;

  /// The mode's state.
  final OcptOnSetState state;

  /// The shot whose panels are shown.
  final OcptShot shot;

  /// Class constructor
  const OcptOnSetStoryboardStrip({super.key, required this.state, required this.shot});

  /// Build the strip as a horizontal [ListView] of tappable frames.
  @override
  Widget build(BuildContext context) {
    final panels = state.storyboardPanelsByShotId[shot.id] ?? const [];
    if (panels.isEmpty) {
      return const SizedBox.shrink();
    }

    final bloc = context.read<OcptOnSetBloc>();
    final gap = OcptOnSetMetrics.of(context).gap;
    final aspectRatio = ocptAspectRatioOf(shot.recordingFormat);

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: panels.length,
        separatorBuilder: (context, index) => SizedBox(width: gap),
        itemBuilder: (context, index) => InkWell(
          onTap: () => bloc.add(OcptOnSetStoryboardViewedEvent(index: index)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ocptRadiusSmall),
            child: OcptStoryboardPicture(
              panel: panels[index],
              aspectRatio: aspectRatio,
              fallbackBuilder: (context) => const OcptStoryboardMissingImage(),
            ),
          ),
        ),
      ),
    );
  }
}
