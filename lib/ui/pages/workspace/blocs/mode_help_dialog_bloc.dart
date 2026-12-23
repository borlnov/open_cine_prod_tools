// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_state.dart';

/// The bloc of one open dialog of the help of a production mode: it writes what the dialog leaves
/// behind (the checkbox, and the mode seen once it is closed).
///
/// It is owned by the dialog, not by the mode: the dialog is a route above the mode, which may be
/// rebuilt, and so its bloc closed, while the dialog is open; what the person ticked and the fact
/// that the help was shown must be written all the same.
class OcptModeHelpDialogBloc extends BlocForMixin<OcptModeHelpDialogState> {
  /// The mode whose help is open.
  final OcptWorkspaceMode mode;

  /// The manager the preferences are written to.
  final OcptPropertiesManager _propertiesManager;

  /// Class constructor, the preferences manager defaulting to the one the global manager
  /// registered.
  OcptModeHelpDialogBloc({
    required this.mode,
    required bool isAutomatic,
    OcptPropertiesManager? propertiesManager,
  }) : _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       super(OcptModeHelpDialogState.init(isAutomatic: isAutomatic));

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptModeHelpDialogAutomaticChangedEvent>(_onAutomaticChanged);
    on<OcptModeHelpDialogClosedEvent>(_onClosed);
  }

  /// Store whether the help opens by itself, for every mode.
  Future<void> _onAutomaticChanged(
    OcptModeHelpDialogAutomaticChangedEvent event,
    Emitter<OcptModeHelpDialogState> emitter,
  ) async {
    await _propertiesManager.modeHelpAutomatic.store(event.isAutomatic);
    emitter(state.copyWithAutomatic(isAutomatic: event.isAutomatic));
  }

  /// Remember that this device showed the help of the mode, then say it was written.
  Future<void> _onClosed(
    OcptModeHelpDialogClosedEvent event,
    Emitter<OcptModeHelpDialogState> emitter,
  ) async {
    try {
      final seenModes = await _propertiesManager.modeHelpSeenModes.load() ?? const {};
      await _propertiesManager.modeHelpSeenModes.store({...seenModes, mode});
    } finally {
      emitter(state.copyWithSettled());
    }
  }
}
