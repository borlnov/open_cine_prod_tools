// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// The two ways out of a sheet of the on-set mode that no widget shows: the system back and the
/// Escape key, each of them closing the sheet the way the cross of its header does.
///
/// Escape closes the sheet only when nothing else wanted the key: a menu or a popover open over the
/// sheet, or a dialog on top of the page, keeps it. A text field of the sheet does not: it would
/// otherwise swallow the key with nothing to do of it.
class OcptOnSetSheetExits extends StatefulWidget {
  /// What closes the sheet.
  final OcptSheetCloser closer;

  /// The sheet.
  final Widget child;

  /// Class constructor
  const OcptOnSetSheetExits({super.key, required this.closer, required this.child});

  /// Create the state listening to the keyboard.
  @override
  State<OcptOnSetSheetExits> createState() => _OcptOnSetSheetExitsState();
}

/// The state of [OcptOnSetSheetExits]: the listener of the Escape key.
class _OcptOnSetSheetExitsState extends State<OcptOnSetSheetExits> {
  /// The route the sheet is drawn in, or null when it is in none.
  ModalRoute<Object?>? _route;

  /// Listen to the keys no focused widget handled.
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addLateKeyEventHandler(_onKeyEvent);
  }

  /// Keep the route the sheet is drawn in.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  /// Build the sheet under a [PopScope] that never lets the page go, and under the shortcut that
  /// takes Escape while the focus is in the sheet.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) {
        widget.closer.close();
      }
    },
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false):
            widget.closer.close,
      },
      child: widget.child,
    ),
  );

  /// Close the sheet when [event] is a press of Escape made while the focus is out of the sheet,
  /// and no other route is over the page.
  KeyEventResult _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        _route?.isCurrent == false) {
      return KeyEventResult.ignored;
    }

    widget.closer.close();

    return KeyEventResult.handled;
  }

  /// Stop listening to the keyboard.
  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_onKeyEvent);
    super.dispose();
  }
}

/// A sheet of the on-set mode that is drawn in no frame of its own (a centred window, a viewer over
/// the whole area): the closer its header registers with, and the [OcptOnSetSheetExits] that use
/// it.
class OcptOnSetClosableSheet extends StatefulWidget {
  /// The panel the sheet shows: when it changes, what the previous sheet registered is forgotten.
  final OcptOnSetPanel panel;

  /// Called to close the sheet when its header registered nothing to call.
  final VoidCallback onClosedFallback;

  /// The sheet.
  final Widget child;

  /// Class constructor
  const OcptOnSetClosableSheet({
    super.key,
    required this.panel,
    required this.onClosedFallback,
    required this.child,
  });

  /// Create the state holding the closer.
  @override
  State<OcptOnSetClosableSheet> createState() => _OcptOnSetClosableSheetState();
}

/// The state of [OcptOnSetClosableSheet]: the closer the header of the sheet registers with.
class _OcptOnSetClosableSheetState extends State<OcptOnSetClosableSheet> {
  /// What every way of closing the sheet calls.
  late final OcptSheetCloser _closer = OcptSheetCloser(fallback: () => widget.onClosedFallback());

  /// Forget what the sheet that is gone registered when the panel changes.
  @override
  void didUpdateWidget(OcptOnSetClosableSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel != widget.panel) {
      _closer.register(null);
    }
  }

  /// Build the sheet with its closer and its exits.
  @override
  Widget build(BuildContext context) => OcptOnSetSheetExits(
    closer: _closer,
    child: OcptSheetScope(closer: _closer, child: widget.child),
  );

  /// Release the closer.
  @override
  void dispose() {
    _closer.dispose();
    super.dispose();
  }
}
