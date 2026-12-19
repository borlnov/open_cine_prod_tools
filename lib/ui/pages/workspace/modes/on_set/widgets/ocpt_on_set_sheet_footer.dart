// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';

/// The foot of a sheet of the on-set mode, where its decisive buttons sit: a hairline above it and
/// the padding of a row of buttons.
class OcptOnSetSheetFooter extends StatelessWidget {
  /// The buttons of the foot.
  final Widget child;

  /// Class constructor
  const OcptOnSetSheetFooter({super.key, required this.child});

  /// Build the foot as a padded [DecoratedBox] with a hairline on top.
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Theme.of(context).colorScheme.onSetHairline)),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: OcptOnSetMetrics.of(context).gap + 4),
      child: child,
    ),
  );
}
