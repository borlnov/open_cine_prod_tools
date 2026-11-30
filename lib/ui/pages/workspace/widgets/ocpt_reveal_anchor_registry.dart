// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The rows currently built under one `OcptRevealScrollTarget`, by table and id, with a callback
/// telling the target that a new one appeared.
class OcptRevealAnchorRegistry extends InheritedWidget {
  /// The context of every anchor built, by `table/row`.
  final Map<String, BuildContext> contexts;

  /// Called when an anchor was built, for the target to look again for the row it wants.
  final VoidCallback onAnchorAdded;

  /// Class constructor
  const OcptRevealAnchorRegistry({
    super.key,
    required this.contexts,
    required this.onAnchorAdded,
    required super.child,
  });

  /// Never tell a dependent: the registry is read, not watched.
  @override
  bool updateShouldNotify(OcptRevealAnchorRegistry oldWidget) => false;

  /// Get the registry around [context], or null, without subscribing to it.
  static OcptRevealAnchorRegistry? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<OcptRevealAnchorRegistry>();

  /// Get the key an anchor of [tableName] and [rowId] is held under.
  static String keyOf(String tableName, String rowId) => "$tableName/$rowId";
}
