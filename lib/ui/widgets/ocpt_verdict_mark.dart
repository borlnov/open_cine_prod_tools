// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The mark of the verdict of a take: a rounded rectangle that always carries the word, green for
/// a good take and red for one that is no good.
///
/// A rectangle carries a word, a square carries an icon and a round carries the circling: no shape
/// serves two meanings. It is a mark to read, never a control. Nothing is drawn for a take with no
/// verdict.
class OcptVerdictMark extends StatelessWidget {
  /// The radius of the mark's corners, in logical pixels.
  static const double radius = 8;

  /// The least height of the mark, in logical pixels: the text inside may make it taller.
  static const double minHeight = 26;

  /// The verdict to show.
  final OcptTakeVerdict verdict;

  /// Class constructor
  const OcptVerdictMark({super.key, required this.verdict});

  /// Build the mark as a [DecoratedBox] around the word of the verdict.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorOf(theme, verdict);
    if (color == null) {
      return const SizedBox.shrink();
    }

    return DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              ocptTakeVerdictLabel(Tr.of(context), verdict),
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(ocptVerdictOnFillColor),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Get the solid fill of the verdict [verdict], the same in every theme, or null for no verdict.
  ///
  /// The [theme] is kept so a caller reads the colour the way it always did.
  static Color? colorOf(ThemeData theme, OcptTakeVerdict verdict) => switch (verdict) {
    OcptTakeVerdict.good => const Color(ocptVerdictGoodFillColor),
    OcptTakeVerdict.noGood => const Color(ocptVerdictNoGoodFillColor),
    OcptTakeVerdict.undecided => null,
  };
}
