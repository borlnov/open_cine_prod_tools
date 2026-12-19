// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// What a take row shows besides the take itself.
typedef OcptOnSetTakeRowData = ({
  OcptTake take,
  bool isTiming,
  bool isViewed,
  bool hasVerdict,
  List<OcptOnSetDeviceSquare> squares,
  String tagsText,
  String identityText,
});

/// One take of a log of takes, framed like every row: its number (ringed in gold when circled), its
/// verdict as a rectangle with its word, an outlined `In progress` while it is timed or an outlined
/// `No verdict`, a square per recording device coloured by its opinion, and how long it ran at the
/// right; under them, in grey, the tags of the take, or what identifies it (lens, reel, file
/// numbers) when it has none, or nothing.
///
/// The take looked at is tinted with the accent, and a tap looks at that take. The first line wraps
/// rather than overflows, so that the row holds at the narrowest width with several cameras.
class OcptOnSetTakeRow extends StatelessWidget {
  /// The take and what is known about it.
  final OcptOnSetTakeRowData data;

  /// Called with the number of the take when the row is tapped.
  final ValueChanged<int> onTakeSelected;

  /// Class constructor
  const OcptOnSetTakeRow({super.key, required this.data, required this.onTakeSelected});

  /// Build the row as an [OcptOnSetRowFrame].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final take = data.take;
    final durationMs = take.durationMs;
    final second = data.tagsText.isNotEmpty ? data.tagsText : data.identityText;
    final verdict = take.verdict;

    return OcptOnSetRowFrame(
      isSelected: data.isViewed,
      onPressed: () => onTakeSelected(take.takeNumber),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 10,
            children: [
              OcptCircledNumber(
                number: take.takeNumber,
                isCircled: take.isCircled,
                style: OcptOnSetTypography.of(context).listCode,
              ),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (data.isTiming)
                      _OcptOnSetTakeTag(text: tr.onSetStatusInProgress, isAccent: true)
                    else if (data.hasVerdict && verdict != OcptTakeVerdict.undecided)
                      OcptVerdictMark(verdict: verdict)
                    else if (data.hasVerdict)
                      _OcptOnSetTakeTag(text: tr.onSetVerdictUndecided, isAccent: false),
                    if (take.isMos)
                      _OcptOnSetTakeTag(text: tr.onSetShotSheetWithoutSound, isAccent: false),
                    for (final square in data.squares) OcptOnSetDeviceSquareMark(square: square),
                  ],
                ),
              ),
              if (durationMs != null)
                Text(
                  ocptFormatTakeDuration(Duration(milliseconds: durationMs)),
                  style: OcptOnSetTypography.of(context).listFigure,
                ),
            ],
          ),
          if (second.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                second,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small outlined tag of a take row: `In progress`, `No verdict`, `No sound`.
class _OcptOnSetTakeTag extends StatelessWidget {
  /// The words of the tag.
  final String text;

  /// Whether the tag is drawn in the accent rather than in grey.
  final bool isAccent;

  /// Class constructor
  const _OcptOnSetTakeTag({required this.text, required this.isAccent});

  /// Build the tag as an outlined [DecoratedBox] of the height of a verdict mark.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isAccent ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: isAccent ? color : theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(OcptVerdictMark.radius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: OcptVerdictMark.minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              text,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
        ),
      ),
    );
  }
}
