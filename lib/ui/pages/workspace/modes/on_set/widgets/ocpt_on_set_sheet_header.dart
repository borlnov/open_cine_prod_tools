// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The header of a sheet of the on-set mode: its title and a button closing it, one
/// [OcptOnSetMetrics.medium] high. A sheet that is a column of the mode, and so never closes, has
/// no [onClosed] and no button.
class OcptOnSetSheetHeader extends StatelessWidget {
  /// The title of the sheet.
  final String title;

  /// Called when the close button is pressed, or null for a header with no close button.
  final VoidCallback? onClosed;

  /// The buttons shown before the close button, if any.
  final List<Widget> actions;

  /// Class constructor
  const OcptOnSetSheetHeader({
    super.key,
    required this.title,
    required this.onClosed,
    this.actions = const [],
  });

  /// Build the header as a [SizedBox] holding a [Row].
  @override
  Widget build(BuildContext context) => SizedBox(
    height: OcptOnSetMetrics.of(context).medium,
    child: Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ...actions,
          if (onClosed != null)
            IconButton(
              tooltip: Tr.of(context).onSetSheetCloseTooltip,
              onPressed: onClosed,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    ),
  );
}
