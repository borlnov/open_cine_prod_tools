// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// The events handled by `OcptWorkspaceBloc`.
sealed class OcptWorkspaceEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptWorkspaceEvent();
}

/// Select a production mode from the bottom mode switcher, and persist it.
class OcptWorkspaceModeSelectedEvent extends OcptWorkspaceEvent {
  /// The mode the user selected.
  final OcptWorkspaceMode mode;

  /// What [mode] should land on once it is up, or null to leave it on its own default — which is
  /// what the mode switcher itself always passes, a user picking a mode from it having designated
  /// nothing but the mode.
  ///
  /// Non-null only when one mode sends the user to another *for a reason*: the breakdown's
  /// `Open in Resources` carries an [OcptResourcesRevealRequest] naming the very record whose sheet
  /// should be showing on arrival.
  final OcptWorkspaceRevealRequest? revealRequest;

  /// The episode [mode] should be showing once it is up, or null to leave the workspace's own
  /// selection untouched — what the mode switcher itself always passes, and what every reveal
  /// naming no particular episode passes too.
  ///
  /// Non-null only when the reveal names a record of a **specific** episode a project holds
  /// several of: the Resources location sheet's own `Open in shot list`
  /// (`OcptShotListRevealRequest`) names the episode its own first linked sequence belongs to, so
  /// the shot list mode that opens is already showing it — switching mode and episode is one
  /// gesture from the user's own point of view, and splitting it into two events would let the
  /// shot list mode's very first load race the episode switch.
  final String? episodeId;

  /// Class constructor
  const OcptWorkspaceModeSelectedEvent({required this.mode, this.revealRequest, this.episodeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, mode, revealRequest, episodeId];
}

/// Report that the mode which was just opened has taken
/// [OcptWorkspaceModeSelectedEvent.revealRequest] into account, so it can be cleared.
///
/// Dispatched by the opened mode itself, on the one build that reads the request. Clearing it is
/// what makes a reveal one-shot: without it, coming back to that mode later would re-reveal a
/// record the user has since navigated away from.
class OcptWorkspaceRevealRequestConsumedEvent extends OcptWorkspaceEvent {
  /// Class constructor
  const OcptWorkspaceRevealRequestConsumedEvent();
}

/// Select an episode from the toolbar's episode selector, built by `OcptWorkspaceShell` itself so
/// the gesture can't drift from one mode to the next.
///
/// Deliberately not persisted: see `OcptWorkspaceState.selectedEpisodeId`'s own doc comment for
/// why a reading preference like this one is cheaper to lose than to store.
class OcptWorkspaceEpisodeSelectedEvent extends OcptWorkspaceEvent {
  /// The id of the episode the user picked.
  final String episodeId;

  /// Class constructor
  const OcptWorkspaceEpisodeSelectedEvent({required this.episodeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, episodeId];
}

/// Reload the project's episodes after `OcptProjectsManager.currentProjectStream` emits.
///
/// Dispatched by the bloc's own stream subscription rather than sent by a widget — see
/// `OcptWorkspaceBloc`'s own doc comment for why entering or leaving a project version preview has
/// to be watched here.
class OcptWorkspaceEpisodesReloadRequestedEvent extends OcptWorkspaceEvent {
  /// Class constructor
  const OcptWorkspaceEpisodesReloadRequestedEvent();
}

/// Change the order of the modes in the bottom bar of a phone, and keep it on this device.
class OcptWorkspacePhoneModeOrderChangedEvent extends OcptWorkspaceEvent {
  /// The chosen order, or null to go back to the classic one.
  final List<OcptWorkspaceMode>? order;

  /// Class constructor
  const OcptWorkspacePhoneModeOrderChangedEvent({required this.order});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, order];
}
