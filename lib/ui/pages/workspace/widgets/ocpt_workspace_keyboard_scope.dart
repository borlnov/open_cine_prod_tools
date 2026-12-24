// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';

/// Whether the on-screen keyboard is up, told to what is drawn under the workspace's `Scaffold`.
///
/// A `Scaffold` shrinks its body with the keyboard and hides the inset from it, so the page
/// measures it above and says it here.
class OcptWorkspaceKeyboardScope extends InheritedWidget {
  /// Whether the keyboard is up.
  final bool isOpen;

  /// Class constructor
  const OcptWorkspaceKeyboardScope({super.key, required this.isOpen, required super.child});

  /// Tell whether the keyboard came or went.
  @override
  bool updateShouldNotify(OcptWorkspaceKeyboardScope oldWidget) => isOpen != oldWidget.isOpen;

  /// Tell whether the keyboard is up, false when [context] is in no scope.
  static bool isOpenOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OcptWorkspaceKeyboardScope>()?.isOpen ?? false;
}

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
