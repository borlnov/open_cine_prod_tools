// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_missing_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

/// The strip of the storyboard panels of a shot that have an image, in their order: the frame of
/// the shot each, with its marks, 96 logical pixels high, side by side in one horizontal scroll.
/// Tapping one opens it full screen.
///
/// A shot with no image draws nothing, and a panel whose file is missing draws the missing image
/// frame.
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
    // The pages of the full screen reader, so that a frame tapped opens on its own.
    final pages = ocptStoryboardPagesOf(
      shots: [shot],
      panelsByShotId: state.storyboardPanelsByShotId,
    );
    if (pages.isEmpty) {
      return const SizedBox.shrink();
    }

    final bloc = context.read<OcptOnSetBloc>();
    final tr = Tr.of(context);
    final gap = OcptOnSetMetrics.of(context).gap;

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pages.length,
        separatorBuilder: (context, index) => SizedBox(width: gap),
        itemBuilder: (context, index) {
          final page = pages[index];

          return Semantics(
            container: true,
            button: true,
            label: "${tr.onSetShotSheetStoryboard} ${page.rank}/${page.total}",
            child: InkWell(
              onTap: () => bloc.add(OcptOnSetStoryboardViewedEvent(index: index)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ocptRadiusSmall),
                child: AspectRatio(
                  aspectRatio: page.aspectRatio,
                  child: OcptStoryboardPicture(
                    isSmall: true,
                    panel: page.panel,
                    aspectRatio: page.aspectRatio,
                    fallbackBuilder: (context) => const OcptStoryboardMissingImage(),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
