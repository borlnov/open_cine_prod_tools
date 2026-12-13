// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

/// The strip of the storyboard panels of a shot, in their order: a 16:9 frame each, 96 logical
/// pixels high, side by side in one horizontal scroll. Tapping one opens it full screen.
///
/// A shot with no panel draws nothing, and a panel whose file is missing draws an empty frame.
class OcptOnSetStoryboardStrip extends StatelessWidget {
  /// The height of the strip, in logical pixels.
  static const double height = 96;

  /// The mode's state.
  final OcptOnSetState state;

  /// The id of the shot whose panels are shown.
  final String shotId;

  /// Class constructor
  const OcptOnSetStoryboardStrip({super.key, required this.state, required this.shotId});

  /// Build the strip as a horizontal [ListView] of tappable frames.
  @override
  Widget build(BuildContext context) {
    final paths = state.storyboardPanelPathsByShotId[shotId] ?? const <String>[];
    if (paths.isEmpty) {
      return const SizedBox.shrink();
    }

    final bloc = context.read<OcptOnSetBloc>();
    final gap = OcptOnSetMetrics.of(context).gap;

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (context, index) => SizedBox(width: gap),
        itemBuilder: (context, index) => InkWell(
          onTap: () => bloc.add(OcptOnSetStoryboardViewedEvent(index: index)),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(ocptRadiusSmall),
              child: OcptReferencedImage(
                path: paths[index],
                fallbackBuilder: (context) => const ColoredBox(color: Colors.black26),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
