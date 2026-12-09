// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The sheet logging the takes of the shot shown, the most recent first.
///
/// A row gives the number of the take (ringed in gold when it is circled), its verdict as a
/// rectangle carrying the word, and how long it ran; tapping it looks at that take. The "?" in the
/// header opens the legend of the marks.
class OcptOnSetTakesSheet extends StatelessWidget {
  /// The code of the shot, as the title says it.
  final String shotCode;

  /// The takes of the shot, in take number order.
  final List<OcptTake> takes;

  /// Called with the number of the take to look at when a row is tapped.
  final ValueChanged<int> onTakeSelected;

  /// Called to open the legend of the marks.
  final VoidCallback onLegendRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetTakesSheet({
    super.key,
    required this.shotCode,
    required this.takes,
    required this.onTakeSelected,
    required this.onLegendRequested,
    required this.onClosed,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: tr.onSetTakesTitle(shotCode),
          onClosed: onClosed,
          actions: [
            IconButton(
              tooltip: tr.onSetMarksLegend,
              onPressed: onLegendRequested,
              icon: const Icon(Icons.help_outline),
            ),
          ],
        ),
        Expanded(
          child: takes.isEmpty
              ? Center(child: Text(tr.onSetTakesEmpty))
              : ListView.builder(
                  itemCount: takes.length,
                  itemBuilder: (context, index) {
                    final take = takes[takes.length - 1 - index];

                    return _OcptOnSetTakeRow(take: take, onTakeSelected: onTakeSelected);
                  },
                ),
        ),
      ],
    );
  }
}

/// One take of [OcptOnSetTakesSheet], a row of one control height.
class _OcptOnSetTakeRow extends StatelessWidget {
  /// The take shown.
  final OcptTake take;

  /// Called with the number of the take when the row is tapped.
  final ValueChanged<int> onTakeSelected;

  /// Class constructor
  const _OcptOnSetTakeRow({required this.take, required this.onTakeSelected});

  /// Build the row as a [ListTile].
  @override
  Widget build(BuildContext context) {
    final durationMs = take.durationMs;

    return ListTile(
      minVerticalPadding: 0,
      leading: OcptCircledNumber(
        number: take.takeNumber,
        isCircled: take.isCircled,
        style: OcptOnSetTypography.of(context).listCode,
      ),
      title: Align(
        alignment: Alignment.centerLeft,
        child: OcptVerdictMark(verdict: take.verdict),
      ),
      trailing: durationMs == null
          ? null
          : Text(
              ocptFormatTakeDuration(Duration(milliseconds: durationMs)),
              style: OcptOnSetTypography.of(context).listFigure,
            ),
      onTap: () => onTakeSelected(take.takeNumber),
    );
  }
}
