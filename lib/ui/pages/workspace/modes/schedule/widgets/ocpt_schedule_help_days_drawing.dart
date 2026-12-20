// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_scaled.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_left_dock.dart';

/// The height of the drawing of the help page on days and slots.
const double _height = 170;

/// The drawing of the help page on days and slots: the days list of the left dock, with its new day
/// button and a day just created.
class OcptScheduleHelpDaysDrawing extends StatelessWidget {
  /// Class constructor
  const OcptScheduleHelpDaysDrawing({super.key});

  /// Build the left dock over the sample day.
  @override
  Widget build(BuildContext context) {
    final day = ocptScheduleHelpDay();

    return OcptScheduleHelpScaled(
      child: SizedBox(
        height: _height,
        child: OcptScheduleLeftDock(
          days: [day],
          selectedDayId: day.id,
          blockCountByDayId: const {},
          firstLocationByDayId: const {},
          alertsOfDay: (_) => const [],
          onDaySelected: (_) {},
          onDayCreated: (_) {},
          onDayDateChangeRequested: null,
          onDayDuplicationRequested: null,
          onDayDeletionRequested: null,
          unplacedGroups: const [],
          episodes: const [],
          storyboardThumbnailPathByShotId: const {},
          selectedShotId: null,
          onShotSelected: (_) {},
        ),
      ),
    );
  }
}
