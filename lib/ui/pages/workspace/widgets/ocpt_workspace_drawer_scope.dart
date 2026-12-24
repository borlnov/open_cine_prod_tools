// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';

/// The link between a mode's left panel and the phone drawer `OcptWorkspaceShell` shows it in.
///
/// On a phone the drawer covers the whole centre, so what is chosen in the panel only shows once
/// the drawer closes. The shell puts this scope around the panel there, and nowhere else.
class OcptWorkspaceDrawerScope extends InheritedWidget {
  /// Called when an entry of the panel was chosen.
  final VoidCallback onEntryPicked;

  /// Class constructor
  const OcptWorkspaceDrawerScope({super.key, required this.onEntryPicked, required super.child});

  /// Tell that no dependent needs rebuilding: the callback is read when a choice is made only.
  @override
  bool updateShouldNotify(OcptWorkspaceDrawerScope oldWidget) => false;

  /// Close the phone drawer [context] is in, after the user chose an entry there; do nothing when
  /// [context] is in none.
  ///
  /// Call it once the event carrying the choice is dispatched. A choice that went through a dialog
  /// may come back after the panel is gone (the window was widened meanwhile): nothing is left to
  /// close then.
  static void entryPicked(BuildContext context) {
    if (!context.mounted) {
      return;
    }

    context.getInheritedWidgetOfExactType<OcptWorkspaceDrawerScope>()?.onEntryPicked();
  }
}
