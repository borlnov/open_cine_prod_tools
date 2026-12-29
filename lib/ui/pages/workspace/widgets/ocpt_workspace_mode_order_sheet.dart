// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// The choice of the order of the modes on a phone: a sheet on a phone, a dialog on a wider window.
///
/// The modes are listed under two headings placed by rank, the bar holding the first
/// [ocptPhoneBarModeCount]. Every move is reported at once.
class OcptWorkspaceModeOrderSheet extends StatefulWidget {
  /// The order shown when the sheet opens, naming every mode once.
  final List<OcptWorkspaceMode> order;

  /// Called with each new order, or with null when it is the classic one again.
  final ValueChanged<List<OcptWorkspaceMode>?> onChanged;

  /// Class constructor
  const OcptWorkspaceModeOrderSheet({super.key, required this.order, required this.onChanged});

  /// Create the state holding the order as it is changed.
  @override
  State<OcptWorkspaceModeOrderSheet> createState() => _OcptWorkspaceModeOrderSheetState();

  /// Show the sheet until it is closed.
  static Future<void> show(
    BuildContext context, {
    required List<OcptWorkspaceMode> order,
    required ValueChanged<List<OcptWorkspaceMode>?> onChanged,
  }) => ocptShowPopupDialog<void>(
    context,
    builder: (context) => OcptWorkspaceModeOrderSheet(order: order, onChanged: onChanged),
  );
}

/// The state of [OcptWorkspaceModeOrderSheet].
class _OcptWorkspaceModeOrderSheetState extends State<OcptWorkspaceModeOrderSheet> {
  /// The order as it is shown.
  late List<OcptWorkspaceMode> _order = widget.order;

  /// Build the sheet as an [OcptPopupDialog] holding the reorderable list.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final rows = _rows();

    return OcptPopupDialog(
      title: Text(tr.workspaceModeOrderTitle),
      content: SizedBox(
        width: 360,
        child: ReorderableListView.builder(
          shrinkWrap: true,
          buildDefaultDragHandles: false,
          header: Text(tr.workspaceModeOrderExplanation, style: theme.textTheme.bodySmall),
          itemCount: rows.length,
          onReorderItem: _onReorder,
          itemBuilder: (context, index) {
            final mode = rows[index];
            if (mode == null) {
              return Padding(
                key: ValueKey(index == 0 ? 'bar-heading' : 'more-heading'),
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  index == 0
                      ? tr.workspaceModeOrderInBarHeading
                      : tr.workspaceModeOrderInMoreHeading,
                  style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                ),
              );
            }

            return ListTile(
              key: ValueKey(mode),
              contentPadding: EdgeInsets.zero,
              leading: Icon(ocptWorkspaceModeIcon(mode)),
              title: Text(ocptWorkspaceModeLabel(tr, mode)),
              trailing: ReorderableDragStartListener(
                index: index,
                child: const SizedBox.square(dimension: 48, child: Icon(Icons.drag_handle)),
              ),
            );
          },
        ),
      ),
      actions: [
        if (!listEquals(_order, ocptClassicPhoneModeOrder))
          TextButton(
            onPressed: _restoreClassicOrder,
            child: Text(tr.workspaceModeOrderClassicAction),
          ),
        FilledButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.workspaceModeOrderDoneAction),
        ),
      ],
    );
  }

  /// Get the rows of the list: the modes, and null for each of the two headings.
  List<OcptWorkspaceMode?> _rows() => [
    null,
    ..._order.take(ocptPhoneBarModeCount),
    null,
    ..._order.skip(ocptPhoneBarModeCount),
  ];

  /// Move the row at [oldIndex] to [newIndex] and report the order it gives.
  ///
  /// A mode taken across the second heading changes of part even when no other mode is passed.
  void _onReorder(int oldIndex, int newIndex) {
    final rows = _rows();
    final mode = rows[oldIndex];
    if (mode == null) {
      return;
    }

    rows
      ..removeAt(oldIndex)
      ..insert(newIndex, mode);
    final order = rows.nonNulls.toList();
    final wasInBar = _order.indexOf(mode) < ocptPhoneBarModeCount;
    final isInBar = rows.indexOf(mode) < rows.lastIndexOf(null);
    var rank = order.indexOf(mode);
    if (!wasInBar && isInBar) {
      rank = math.min(rank, ocptPhoneBarModeCount - 1);
    } else if (wasInBar && !isInBar) {
      rank = math.max(rank, ocptPhoneBarModeCount);
    }
    order
      ..remove(mode)
      ..insert(rank, mode);
    if (listEquals(order, _order)) {
      return;
    }

    setState(() => _order = order);
    widget.onChanged(listEquals(order, ocptClassicPhoneModeOrder) ? null : order);
  }

  /// Show the classic order again, and report that no order is chosen.
  void _restoreClassicOrder() {
    setState(() => _order = ocptClassicPhoneModeOrder);
    widget.onChanged(null);
  }
}
