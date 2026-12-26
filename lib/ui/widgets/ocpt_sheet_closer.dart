// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag.dart';

/// The way every gesture that closes a sheet (the scrim, a drag down, the system back, the Escape
/// key) reaches the sheet's own close button.
///
/// The header of the sheet on show registers what its cross does, so that every way of closing does
/// exactly that, with whatever it must flush before: nothing typed in a sheet is lost by a gesture
/// the cross would have kept it from losing. A sheet that has no way out but its own answers locks
/// the closer, and no gesture closes it then. The frame forgets what was registered whenever the
/// sheet it holds changes, so a callback of a sheet that is gone never runs.
class OcptSheetCloser extends ChangeNotifier {
  /// What closes the sheet when nothing is registered.
  final VoidCallback fallback;

  /// What a drag on the handle of the frame does for a sheet that resizes with it, or null for a
  /// sheet that only closes.
  OcptSheetDrag? drag;

  /// What the cross of the header of the sheet on show does, or null while none registered.
  VoidCallback? _onClosed;

  /// Whether the sheet on show has no way out.
  bool _isLocked = false;

  /// Tell whether the sheet on show has no way out but its own answers.
  bool get isLocked => _isLocked;

  /// Class constructor
  OcptSheetCloser({required this.fallback});

  /// Register [onClosed] as what the cross of the sheet on show does, which unlocks the closer and
  /// forgets the drag of the previous sheet, or null to forget what was registered.
  void register(VoidCallback? onClosed) {
    _onClosed = onClosed;
    drag = null;
    _setLocked(false);
  }

  /// Lock the closer: the sheet on show has no way out, and no gesture closes it.
  void lock() {
    _onClosed = null;
    drag = null;
    _setLocked(true);
  }

  /// Hold [value] as the lock, and tell the listeners once the frame is built.
  void _setLocked(bool value) {
    if (_isLocked == value) {
      return;
    }

    _isLocked = value;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (hasListeners) {
        notifyListeners();
      }
    });
  }

  /// Close the sheet the way its cross does, or do nothing while the closer is locked.
  void close() {
    if (_isLocked) {
      return;
    }

    (_onClosed ?? fallback)();
  }
}
