// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';

/// The text a block's hour is replaced by while the timeline could not place the block.
const String _ocptOnSetUnknownHour = '–';

/// The body of the on-set mode for the production and the unit manager, who ask what is coming up
/// in the day.
///
/// A column of 56 px rows: the next meal, the next move and where it leads, the expected wrap, how
/// many shots were shot out of those planned (which opens the list of the day), the alert of the
/// shots still to complete when there are some (which opens the same list), then what the next
/// sequences ask production, catering and vehicles to bring. A row whose data does not exist is
/// absent. The body only reads.
class OcptOnSetProductionBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetProductionBody({super.key, required this.state});

  /// Build the rows as a scrolling [OcptOnSetRoleColumn].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final prep = state.prep;
    final progress = state.progress;
    final meal = prep.nextMeal;
    final travel = prep.nextTravel;
    final wrap = prep.wrap;
    final place = state.places.locationNameOf(travel?.locationId);
    void openList() => modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp));
    final bring = [
      for (final sequence in prep.sequences)
        (sequence, sequence.itemsOf(ocptOnSetProductionCategories)),
    ];

    return OcptOnSetRoleColumn(
      children: [
        if (meal != null)
          _OcptOnSetProductionLine(
            icon: Icons.restaurant_outlined,
            text: tr.onSetProdNextMeal(_hourOf(meal)),
          ),
        if (travel != null)
          _OcptOnSetProductionLine(
            icon: Icons.directions_car_outlined,
            text: place == null
                ? tr.onSetProdNextTravel(_hourOf(travel))
                : tr.onSetProdNextTravelTo(_hourOf(travel), place),
          ),
        if (wrap != null)
          _OcptOnSetProductionLine(
            icon: Icons.flag_outlined,
            text: tr.onSetProdWrap(_hourOf(wrap)),
          ),
        OcptOnSetCardsProductionRow(state: state),
        if (progress.plannedCount > 0)
          OcptOnSetRoleRow(
            label: tr.onSetProdProgress(progress.shotCount, progress.plannedCount),
            onPressed: openList,
          ),
        if (progress.toComplete.isNotEmpty)
          OcptOnSetRoleRow(
            label: tr.onSetProdToComplete(progress.toComplete.length),
            onPressed: openList,
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(tr.onSetProdBringTitle, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (prep.sequences.isEmpty)
          OcptOnSetPrepEmptyLine(text: tr.onSetPrepNoSequence)
        else if (bring.every((entry) => entry.$2.isEmpty))
          OcptOnSetPrepEmptyLine(text: tr.onSetProdNothingToBring)
        else
          for (final (sequence, items) in bring)
            if (items.isNotEmpty) ...[
              OcptOnSetPrepSequenceTitle(sequence: sequence),
              for (final item in items) OcptOnSetPrepItemRow(item: item),
            ],
        SizedBox(height: OcptOnSetMetrics.of(context).gap),
      ],
    );
  }

  /// Get the hour a block starts at, or a dash while the timeline could not place it.
  String _hourOf(OcptOnSetPrepBlock block) {
    final minute = block.startMinute;

    return minute == null ? _ocptOnSetUnknownHour : ocptFormatDayMinute(minute);
  }
}

/// A line of the production body that only tells, [OcptOnSetMetrics.medium] high.
class _OcptOnSetProductionLine extends StatelessWidget {
  /// The icon in front of the words.
  final IconData icon;

  /// The words of the line.
  final String text;

  /// Class constructor
  const _OcptOnSetProductionLine({required this.icon, required this.text});

  /// Build the line.
  @override
  Widget build(BuildContext context) => SizedBox(
    height: OcptOnSetMetrics.of(context).medium,
    child: Row(
      spacing: OcptOnSetMetrics.of(context).gap,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}
