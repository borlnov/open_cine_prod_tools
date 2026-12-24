// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// The header of a sheet of the on-set mode: its title, its actions and a button closing it, one
/// [OcptOnSetMetrics.medium] high at least. A sheet that is a column of the mode, and so never
/// closes, has no [onClosed] and no button.
///
/// The actions and the cross are bordered squares. In a framed sheet the header registers what its
/// cross does with the frame, so that the scrim, a drag down, the system back and Escape close it
/// the same way, and a drag down on the header closes it.
class OcptOnSetSheetHeader extends StatelessWidget {
  /// The title of the sheet.
  final String title;

  /// Called when the close button is pressed, or null for a header with no close button.
  final VoidCallback? onClosed;

  /// The buttons shown before the close button, if any.
  final List<Widget> actions;

  /// The widget shown before the title (a back button), or null for none.
  final Widget? leading;

  /// Class constructor
  const OcptOnSetSheetHeader({
    super.key,
    required this.title,
    required this.onClosed,
    this.actions = const [],
    this.leading,
  });

  /// Build the header as a [Row] under a drag zone.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    OcptSheetScope.maybeOf(context)?.register(onClosed);
    final squares = theme.copyWith(
      iconButtonTheme: IconButtonThemeData(
        style: ocptOnSetSquareButtonStyle(
          theme.colorScheme,
          side: OcptOnSetMetrics.of(context).small,
        ).merge(theme.iconButtonTheme.style),
      ),
    );

    return OcptSheetDragZone(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: OcptOnSetMetrics.of(context).medium),
        child: Padding(
          padding: EdgeInsets.only(left: leading == null ? 16 : 12, right: 12),
          child: Theme(
            data: squares,
            child: Row(
              spacing: 8,
              children: [
                ?leading,
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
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
        ),
      ),
    );
  }
}
