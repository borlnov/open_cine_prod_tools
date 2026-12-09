// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The sheet opened by the toolbar chip: which shooting day the mode follows, and the size of the
/// text on this device.
class OcptOnSetDaySheet extends StatelessWidget {
  /// The shooting days, in day order.
  final List<OcptShootingDay> days;

  /// The id of the day followed, or null.
  final String? selectedDayId;

  /// The size of the text.
  final OcptOnSetTextSize textSize;

  /// Called with the id of the day to follow.
  final ValueChanged<String> onDaySelected;

  /// Called with the size of the text to use.
  final ValueChanged<OcptOnSetTextSize> onTextSizeSelected;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetDaySheet({
    super.key,
    required this.days,
    required this.selectedDayId,
    required this.textSize,
    required this.onDaySelected,
    required this.onTextSizeSelected,
    required this.onClosed,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final dateFormat = DateFormat.MMMEd(Localizations.localeOf(context).toString());

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetSheetDayTitle, onClosed: onClosed),
        Expanded(
          child: ListView.builder(
            itemCount: days.length,
            itemBuilder: (context, index) {
              final day = days[index];

              return SizedBox(
                height: OcptOnSetMetrics.of(context).medium,
                child: ListTile(
                  selected: day.id == selectedDayId,
                  title: Text.rich(
                    TextSpan(
                      text: ocptScheduleDayTagLabel(tr, day.dayNumber),
                      children: [
                        TextSpan(
                          text: " · ${dateFormat.format(day.date)}",
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: day.id == selectedDayId ? Text(tr.onSetDayFollowed) : null,
                  onTap: () => onDaySelected(day.id),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(tr.onSetSheetTextSizeTitle, style: theme.textTheme.titleMedium),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Row(
            spacing: OcptOnSetMetrics.of(context).gap,
            children: [
              for (final size in OcptOnSetTextSize.values)
                Expanded(
                  child: size == textSize
                      ? OutlinedButton(
                          style: ocptOnSetSelectedButtonStyle(theme.colorScheme)
                              .merge(ocptOnSetSmallLabelStyle(OcptOnSetTypography.of(context))),
                          onPressed: () => onTextSizeSelected(size),
                          child: Text(_labelOf(tr, size)),
                        )
                      : OutlinedButton(
                          style: ocptOnSetSmallLabelStyle(OcptOnSetTypography.of(context)),
                          onPressed: () => onTextSizeSelected(size),
                          child: Text(_labelOf(tr, size)),
                        ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Get the label of [size].
  String _labelOf(Tr tr, OcptOnSetTextSize size) => switch (size) {
    OcptOnSetTextSize.normal => tr.onSetTextSizeNormal,
    OcptOnSetTextSize.large => tr.onSetTextSizeLarge,
    OcptOnSetTextSize.extraLarge => tr.onSetTextSizeExtraLarge,
  };
}
