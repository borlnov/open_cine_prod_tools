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
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The sheet opened by the toolbar chip: which shooting day the mode follows, which role it is
/// shown for, and the size of the text on this device.
///
/// A role is a view, not a permission: choosing one changes what the body shows and nothing else.
class OcptOnSetDaySheet extends StatelessWidget {
  /// The shooting days, in day order.
  final List<OcptShootingDay> days;

  /// The id of the day followed, or null.
  final String? selectedDayId;

  /// The role the mode is shown for.
  final OcptOnSetRole role;

  /// The size of the text.
  final OcptOnSetTextSize textSize;

  /// Called with the id of the day to follow.
  final ValueChanged<String> onDaySelected;

  /// Called with the role to show the mode for.
  final ValueChanged<OcptOnSetRole> onRoleSelected;

  /// Called with the size of the text to use.
  final ValueChanged<OcptOnSetTextSize> onTextSizeSelected;

  /// Whether the crew tracks the offload of its cards, which the last row says.
  final bool isTrackingCards;

  /// Called to open the option tracking the offload of the cards, or null to leave the row out.
  final VoidCallback? onCardTrackingRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetDaySheet({
    super.key,
    required this.days,
    required this.selectedDayId,
    required this.role,
    required this.textSize,
    required this.onDaySelected,
    required this.onRoleSelected,
    required this.onTextSizeSelected,
    required this.onClosed,
    this.isTrackingCards = false,
    this.onCardTrackingRequested,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final dateFormat = DateFormat.MMMEd(Localizations.localeOf(context).toString());

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetSheetDayTitle, onClosed: onClosed),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, index) {
                  final day = days[index];

                  return SizedBox(
                    height: metrics.medium,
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
              SliverToBoxAdapter(
                child: _OcptOnSetSheetGroupTitle(
                  title: tr.onSetSheetRoleTitle,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                ),
              ),
              SliverList.builder(
                itemCount: OcptOnSetRole.values.length,
                itemBuilder: (context, index) {
                  final candidate = OcptOnSetRole.values[index];

                  return SizedBox(
                    height: metrics.medium,
                    child: ListTile(
                      selected: candidate == role,
                      title: Text(
                        ocptOnSetRoleLabel(tr, candidate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: candidate == role ? const Icon(Icons.check) : null,
                      onTap: () => onRoleSelected(candidate),
                    ),
                  );
                },
              ),
              SliverToBoxAdapter(
                child: _OcptOnSetSheetGroupTitle(
                  title: tr.onSetSheetTextSizeTitle,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    spacing: metrics.gap,
                    children: [
                      for (final size in OcptOnSetTextSize.values)
                        Expanded(
                          child: size == textSize
                              ? OutlinedButton(
                                  style: ocptOnSetSelectedButtonStyle(theme.colorScheme).merge(
                                    ocptOnSetSmallLabelStyle(OcptOnSetTypography.of(context)),
                                  ),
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
              ),
              if (onCardTrackingRequested != null)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: metrics.medium,
                    child: ListTile(
                      title: Text(
                        isTrackingCards ? tr.onSetCardsOptionOn : tr.onSetCardsOptionOff,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: onCardTrackingRequested,
                    ),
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

/// The title of a group of the day sheet.
class _OcptOnSetSheetGroupTitle extends StatelessWidget {
  /// The title.
  final String title;

  /// The space around the title.
  final EdgeInsets padding;

  /// Class constructor
  const _OcptOnSetSheetGroupTitle({required this.title, required this.padding});

  /// Build the title, aligned to the start.
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
