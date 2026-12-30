// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// How a bar of the production's timeline is painted.
///
/// Lateness and "after the milestone" are also written in words beside the title and in the bar's
/// label: the colours never carry them alone.
class OcptProductionTimelineBarStyle extends Equatable {
  /// The colour inside the bar.
  final Color fill;

  /// The colour of the outline.
  final Color border;

  /// Whether stripes are drawn across the bar, a late task under way.
  final bool isHatched;

  /// The colour of the mark at the end of a bar due after its milestone, or null.
  final Color? afterMilestone;

  /// Class constructor
  const OcptProductionTimelineBarStyle({
    required this.fill,
    required this.border,
    required this.isHatched,
    required this.afterMilestone,
  });

  /// Create the style of the bar of a task of status [status], late or due after its milestone, in
  /// the theme of [context].
  factory OcptProductionTimelineBarStyle.of(
    BuildContext context, {
    required OcptTaskStatus status,
    required bool isLate,
    required bool isAfterMilestone,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final done =
        Theme.of(context).extension<OcptSpecificColors>()?.shotStatusShot ?? scheme.primary;
    final (fill, border) = isLate
        ? (scheme.error.withValues(alpha: 0.22), scheme.error)
        : switch (status) {
            OcptTaskStatus.toDo => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
            OcptTaskStatus.inProgress => (scheme.primary, scheme.primary),
            OcptTaskStatus.done => (done.withValues(alpha: 0.28), done),
          };

    return OcptProductionTimelineBarStyle(
      fill: fill,
      border: border,
      isHatched: isLate && status == OcptTaskStatus.inProgress,
      afterMilestone: isAfterMilestone ? ocptWarningColor(context) : null,
    );
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [fill, border, isHatched, afterMilestone];
}
