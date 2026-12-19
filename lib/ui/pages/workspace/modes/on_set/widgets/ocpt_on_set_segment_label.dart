// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';

/// The label of a segment of the on-set mode's segmented controls.
///
/// The segments share the width of the sheet, so the label stays on one line and grows with the
/// text size only as far as [OcptOnSetTypography.largeTextMaxScale], ending in an ellipsis when
/// even that is too wide.
class OcptOnSetSegmentLabel extends StatelessWidget {
  /// The words of the segment.
  final String label;

  /// Class constructor
  const OcptOnSetSegmentLabel(this.label, {super.key});

  /// Build the label as a [Text].
  @override
  Widget build(BuildContext context) => Text(
    label,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    textScaler: OcptOnSetTypography.largeScalerOf(context),
  );
}
