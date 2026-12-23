// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_mode_help_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_state.dart';

/// The bloc of the help of one production mode: it decides when the help opens by itself, from
/// what this device remembers of it (the modes seen, and whether the help opens by itself at all).
///
/// It knows nothing of the content of the help, nor of what the mode shows: the mode hands it the
/// one thing it knows about the screen (whether the help may open now), and a host widget turns
/// its [OcptModeHelpState.request] into a dialog.
///
/// Both preferences are local to the device, never written into the project. The bloc only reads
/// them: what the open dialog leaves behind is written by `OcptModeHelpDialogBloc`, which the
/// dialog owns.
class OcptModeHelpBloc extends BlocForMixin<OcptModeHelpState> {
  /// The mode whose help this is.
  final OcptWorkspaceMode mode;

  /// The manager the preferences are read from.
  final OcptPropertiesManager _propertiesManager;

  /// Class constructor, the preferences manager defaulting to the one the global manager
  /// registered.
  OcptModeHelpBloc({required this.mode, OcptPropertiesManager? propertiesManager})
    : _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
      super(const OcptModeHelpState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptModeHelpOpeningEvaluatedEvent>(_onOpeningEvaluated);
    on<OcptModeHelpRequestedEvent>(_onRequested);
    on<OcptModeHelpRequestHandledEvent>(
      (event, emitter) => emitter(state.copyWithRequestHandled()),
    );
  }

  /// Ask for the help to open by itself when nothing stands in the way, the preference is on and
  /// the mode was never seen. The opening is decided once: when something stands in the way, the
  /// mode is not marked as seen and waits for its next opening.
  Future<void> _onOpeningEvaluated(
    OcptModeHelpOpeningEvaluatedEvent event,
    Emitter<OcptModeHelpState> emitter,
  ) async {
    final isAutomatic = await _propertiesManager.modeHelpAutomatic.loadOr(true);
    final seenModes = await _propertiesManager.modeHelpSeenModes.loadOr(const {});
    // Nothing is awaited between this check and the emit, so that two evaluations decide once.
    if (state.hasEvaluated) {
      return;
    }

    final isDue = event.canOpenAutomatically && isAutomatic && !seenModes.contains(mode);
    emitter(
      state.copyWithEvaluated(
        cause: isDue ? OcptModeHelpCause.automatic : null,
        isAuto: isAutomatic,
      ),
    );
  }

  /// Ask for the help to open, whatever the preferences say.
  Future<void> _onRequested(
    OcptModeHelpRequestedEvent event,
    Emitter<OcptModeHelpState> emitter,
  ) async {
    final isAutomatic = await _propertiesManager.modeHelpAutomatic.loadOr(true);
    emitter(state.copyWithRequested(cause: OcptModeHelpCause.manual, isAuto: isAutomatic));
  }
}
