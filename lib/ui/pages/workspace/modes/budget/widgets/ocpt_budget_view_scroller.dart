// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';

/// The height under which a budget view on a phone scrolls rather than squeezing what it keeps in
/// place, in logical pixels.
const double _ocptBudgetViewMinHeight = 520;

/// The budget view shown, at least as tall as its fixed parts need on a phone, with [clearance] of
/// scrollable room after it.
///
/// A view takes the whole height it is given, as it does on a wider window, and nothing is taken
/// from it: scrolling on brings what it keeps in place at its foot above the floating add button.
/// The tree is the same at every width, so that the view keeps its state when a phone is turned.
class OcptBudgetViewScroller extends StatelessWidget {
  /// The room left to scroll after the view.
  final double clearance;

  /// The view.
  final Widget child;

  /// Class constructor
  const OcptBudgetViewScroller({super.key, required this.clearance, required this.child});

  /// Build the view inside a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isPhone = ocptIsPhoneWidth(MediaQuery.sizeOf(context).width);
      final height = isPhone
          ? math.max(constraints.maxHeight, _ocptBudgetViewMinHeight)
          : constraints.maxHeight;

      return SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.only(bottom: clearance),
          child: SizedBox(height: height, child: child),
        ),
      );
    },
  );
}
