// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';

/// The widget measuring the keyboard for [OcptWorkspaceKeyboardScope]: it goes above the
/// `Scaffold` of the workspace.
class OcptWorkspaceKeyboardMeter extends StatelessWidget {
  /// What is told whether the keyboard is up.
  final Widget child;

  /// Class constructor
  const OcptWorkspaceKeyboardMeter({super.key, required this.child});

  /// Build the scope from the inset the keyboard takes.
  @override
  Widget build(BuildContext context) =>
      OcptWorkspaceKeyboardScope(isOpen: MediaQuery.viewInsetsOf(context).bottom > 0, child: child);
}
