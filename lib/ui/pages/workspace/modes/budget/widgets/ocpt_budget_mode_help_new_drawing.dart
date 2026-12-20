// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_new_gesture_card.dart';

/// The drawing of the first page of the budget help: the new button (the floating one where the
/// room is short) and the first answers the window it opens offers, one of them picked.
class OcptBudgetModeHelpNewDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBudgetModeHelpNewDrawing({super.key});

  /// Build the button over two of the cards of the window, as a [Column].
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerRight,
        // Where the room is short the mode's only button is the floating one, icon only.
        child: ocptIsCompactWidth(MediaQuery.sizeOf(context).width)
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FloatingActionButton(
                  heroTag: null,
                  onPressed: () {},
                  tooltip: Tr.of(context).budgetHeaderNewAction,
                  child: const Icon(Icons.add),
                ),
              )
            : FilledButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.add, size: 16),
                label: Text(Tr.of(context).budgetHeaderNewAction),
              ),
      ),
      const SizedBox(height: 8),
      OcptBudgetNewGestureCard(
        gesture: OcptBudgetGesture.addQuoteLine,
        isSelected: true,
        onSelected: () {},
      ),
      const SizedBox(height: 6),
      OcptBudgetNewGestureCard(
        gesture: OcptBudgetGesture.recordExpense,
        isSelected: false,
        onSelected: () {},
      ),
    ],
  );
}
