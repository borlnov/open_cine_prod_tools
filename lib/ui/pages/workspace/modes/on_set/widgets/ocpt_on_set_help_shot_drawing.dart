// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_next_up.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';

/// The drawing of the first page of the help of the on-set mode: the banner of the shot being shot,
/// and where `Next up` is to choose another one (the access of the bottom bar, or the column of
/// the wide layout).
class OcptOnSetHelpShotDrawing extends StatelessWidget {
  /// Whether the layout is the wide one, with no bottom bar.
  final bool isWide;

  /// Class constructor
  const OcptOnSetHelpShotDrawing({super.key, required this.isWide});

  /// Build the banner and `Next up`.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final banner = OcptOnSetShotBanner(
      shot: ocptOnSetHelpSampleShot(tr.onSetHelpSampleShotSize),
      isConsulted: false,
    );

    if (isWide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OcptOnSetHelpNextUp(isColumn: true),
            Expanded(
              child: Align(alignment: Alignment.topCenter, child: banner),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        banner,
        Padding(
          padding: EdgeInsets.all(metrics.gap * 1.5),
          child: const Align(
            alignment: Alignment.centerRight,
            child: OcptOnSetHelpNextUp(isColumn: false),
          ),
        ),
      ],
    );
  }
}

/// Build the shot the drawings of the help show, which belongs to no project.
OcptShot ocptOnSetHelpSampleShot(String shotSize) => OcptShot(
  id: "help-sample",
  screenplayId: "",
  sceneId: null,
  orphanedHeading: null,
  position: 2,
  shotSize: shotSize,
  abbreviation: "",
  framing: "",
  cameraMove: "",
  lens: "",
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 0,
  difficultyCamera: 0,
  difficultyActing: 0,
  difficultySound: 0,
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: "2/3",
  averageDifficulty: 0,
);
