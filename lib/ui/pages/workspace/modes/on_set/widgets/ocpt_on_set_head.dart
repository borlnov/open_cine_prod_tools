// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';

/// The head of the shot area: the banner, and the central gesture of the role to its right when
/// the area is wide enough for both, under it otherwise.
class OcptOnSetHead extends StatelessWidget {
  /// The width under which the gesture goes under the banner, in logical pixels.
  static const double sideBySideFrom = 440;

  /// The banner of the shot.
  final Widget banner;

  /// The gesture, or null while the bottom bar holds it or there is none.
  final Widget? gesture;

  /// Whether the shot is only viewed, which changes the strip drawn behind both.
  final bool isConsulted;

  /// Class constructor
  const OcptOnSetHead({
    super.key,
    required this.banner,
    required this.gesture,
    required this.isConsulted,
  });

  /// Build the banner alone, beside the gesture or over it.
  @override
  Widget build(BuildContext context) {
    final head = gesture;
    if (head == null) {
      return banner;
    }

    final strip = OcptOnSetShotBanner.stripOf(
      Theme.of(context).colorScheme,
      isConsulted: isConsulted,
    );

    return DecoratedBox(
      decoration: strip,
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= sideBySideFrom
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: banner),
                    head,
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  banner,
                  Align(alignment: Alignment.centerRight, child: head),
                ],
              ),
      ),
    );
  }
}
