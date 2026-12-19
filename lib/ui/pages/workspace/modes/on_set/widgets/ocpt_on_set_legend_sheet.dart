// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The sheet explaining the marks the mode draws, each at its real size beside its meaning: the
/// circled take, the verdict of the script supervisor and the opinion of a device.
///
/// Nothing in it is touched but the button closing it.
class OcptOnSetLegendSheet extends StatelessWidget {
  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetLegendSheet({super.key, required this.onClosed});

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetLegendTitle, onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _OcptOnSetLegendBlock(
                marks: [
                  OcptCircledNumber(
                    number: 4,
                    isCircled: true,
                    style: OcptOnSetTypography.of(context).listCode,
                  ),
                ],
                text: tr.onSetLegendCircled,
              ),
              _OcptOnSetLegendBlock(
                marks: const [
                  OcptVerdictMark(verdict: OcptTakeVerdict.good),
                  OcptVerdictMark(verdict: OcptTakeVerdict.partial),
                  OcptVerdictMark(verdict: OcptTakeVerdict.noGood),
                ],
                text: tr.onSetLegendVerdict,
              ),
              _OcptOnSetLegendBlock(
                marks: [
                  const OcptOnSetDeviceSquareMark(
                    square: (label: 'A', opinion: OcptTakeVerdict.good),
                  ),
                  const OcptOnSetDeviceSquareMark(
                    square: (label: 'B', opinion: OcptTakeVerdict.partial),
                  ),
                  const OcptOnSetDeviceSquareMark(
                    square: (label: 'C', opinion: OcptTakeVerdict.noGood),
                  ),
                  OcptOnSetDeviceSquareMark(
                    square: (label: tr.onSetRoleChipSound, opinion: OcptTakeVerdict.undecided),
                  ),
                ],
                text: tr.onSetLegendDeviceOpinion,
              ),
              _OcptOnSetLegendBlock(
                marks: [
                  SizedBox(
                    width: 104,
                    child: OcptFileNumberMark(
                      fileNumber: 'C012',
                      isVerified: false,
                      height: 40,
                      style: OcptOnSetTypography.of(context).listCode,
                    ),
                  ),
                  SizedBox(
                    width: 104,
                    child: OcptFileNumberMark(
                      fileNumber: 'C012',
                      isVerified: true,
                      height: 40,
                      style: OcptOnSetTypography.of(context).listCode,
                    ),
                  ),
                ],
                text: tr.onSetLegendFileNumber,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One block of [OcptOnSetLegendSheet]: marks drawn at their real size, and what they mean.
class _OcptOnSetLegendBlock extends StatelessWidget {
  /// The marks of the block.
  final List<Widget> marks;

  /// What the marks mean.
  final String text;

  /// Class constructor
  const _OcptOnSetLegendBlock({required this.marks, required this.text});

  /// Build the block as a [Row].
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: marks),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    ),
  );
}
