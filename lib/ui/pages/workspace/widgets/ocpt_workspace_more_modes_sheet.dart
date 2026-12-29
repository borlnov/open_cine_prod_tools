// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// The number of modes on one row of [OcptWorkspaceMoreModesSheet].
const _columnCount = 4;

/// What was chosen in [OcptWorkspaceMoreModesSheet].
sealed class OcptMoreModesAnswer {
  /// Class constructor
  const OcptMoreModesAnswer();
}

/// The answer naming the mode picked in [OcptWorkspaceMoreModesSheet].
class OcptMoreModesPicked extends OcptMoreModesAnswer {
  /// The picked mode.
  final OcptWorkspaceMode mode;

  /// Class constructor
  const OcptMoreModesPicked(this.mode);
}

/// The answer asking to choose the order of the modes.
class OcptMoreModesOrderRequested extends OcptMoreModesAnswer {
  /// Class constructor
  const OcptMoreModesOrderRequested();
}

/// The modes a phone's bottom bar has no room for, and the way to choose their order: a sheet on a
/// phone, a dialog on a wider window.
class OcptWorkspaceMoreModesSheet extends StatelessWidget {
  /// The modes to list, in their order.
  final List<OcptWorkspaceMode> modes;

  /// The currently active mode.
  final OcptWorkspaceMode activeMode;

  /// How many conflicts wait for a decision in each mode.
  final Map<OcptWorkspaceMode, int> openConflictCounts;

  /// Class constructor
  const OcptWorkspaceMoreModesSheet({
    super.key,
    required this.modes,
    required this.activeMode,
    required this.openConflictCounts,
  });

  /// Build the sheet as an [OcptPopupDialog] holding the grid of modes.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptPopupDialog(
      title: Text(tr.workspaceModeOtherModesTitle),
      isScrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var start = 0; start < modes.length; start += _columnCount)
              SizedBox(
                height: ocpt_theme.ocptModeSwitcherHeight,
                child: Row(
                  children: [
                    for (var index = start; index < start + _columnCount; index++)
                      Expanded(
                        child: index < modes.length
                            ? OcptWorkspaceModeEntry(
                                mode: modes[index],
                                isActive: modes[index] == activeMode,
                                openConflictCount: openConflictCounts[modes[index]] ?? 0,
                                onTap: () => _answer(OcptMoreModesPicked(modes[index])),
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _answer(const OcptMoreModesOrderRequested()),
          child: Text(tr.workspaceModeChooseOrderAction),
        ),
      ],
    );
  }

  /// Close the sheet with [answer].
  void _answer(OcptMoreModesAnswer answer) => globalGetIt().get<OcptRouterManager>().pop(answer);

  /// Show the sheet and answer what was chosen, null when it is closed without a choice.
  static Future<OcptMoreModesAnswer?> show(
    BuildContext context, {
    required List<OcptWorkspaceMode> modes,
    required OcptWorkspaceMode activeMode,
    required Map<OcptWorkspaceMode, int> openConflictCounts,
  }) => ocptShowPopupDialog<OcptMoreModesAnswer>(
    context,
    builder: (context) => OcptWorkspaceMoreModesSheet(
      modes: modes,
      activeMode: activeMode,
      openConflictCounts: openConflictCounts,
    ),
  );
}
