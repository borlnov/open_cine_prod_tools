// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor_registry.dart';

/// Mark a row of a list or a tree as the place of an object, so that an `OcptRevealScrollTarget`
/// above scrolls to it when a `Go to the object` names it.
///
/// It draws nothing of its own and costs nothing without a target above it.
class OcptRevealAnchor extends StatefulWidget {
  /// The SQL name of the table of the object the row shows.
  final String tableName;

  /// The id of the object the row shows.
  final String rowId;

  /// The row.
  final Widget child;

  /// Class constructor
  const OcptRevealAnchor({
    super.key,
    required this.tableName,
    required this.rowId,
    required this.child,
  });

  /// Create the [_OcptRevealAnchorState] registering the row.
  @override
  State<OcptRevealAnchor> createState() => _OcptRevealAnchorState();
}

/// The state of [OcptRevealAnchor].
class _OcptRevealAnchorState extends State<OcptRevealAnchor> {
  /// The registry the row is held in, or null without a target.
  OcptRevealAnchorRegistry? _registry;

  /// The key the row is held under.
  String? _key;

  /// Register the row once its place is known.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _register();
  }

  /// Register the row again when it shows another object.
  @override
  void didUpdateWidget(OcptRevealAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tableName != widget.tableName || oldWidget.rowId != widget.rowId) {
      _register();
    }
  }

  /// Build [OcptRevealAnchor.child].
  @override
  Widget build(BuildContext context) => widget.child;

  /// Forget the row.
  @override
  void dispose() {
    _unregister();
    super.dispose();
  }

  /// Hold the row under its table and id, and tell the target.
  void _register() {
    _unregister();
    final registry = OcptRevealAnchorRegistry.maybeOf(context);
    if (registry == null) {
      return;
    }

    final key = OcptRevealAnchorRegistry.keyOf(widget.tableName, widget.rowId);
    _registry = registry;
    _key = key;
    registry.contexts[key] = context;
    registry.onAnchorAdded();
  }

  /// Forget the row, unless another row took its key since.
  void _unregister() {
    final key = _key;
    final registry = _registry;
    if (registry != null && key != null && identical(registry.contexts[key], context)) {
      registry.contexts.remove(key);
    }
    _registry = null;
    _key = null;
  }
}
