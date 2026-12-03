// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_presence_roster.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/hosting_qr_kind.dart';

/// The events handled by `OcptHostingBloc`.
sealed class OcptHostingEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptHostingEvent();
}

/// Report a new value off `OcptRelayHostManager.stateStream` — the bloc's own subscription to it
/// forwards every state the manager moves through as one of these.
class OcptHostingHostStateChangedEvent extends OcptHostingEvent {
  /// The host state just reported.
  final OcptRelayHostState hostState;

  /// Class constructor
  const OcptHostingHostStateChangedEvent(this.hostState);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, hostState];
}

/// Report a new value off `OcptSyncManager.presenceRosterStream` — the bloc's own subscription to
/// it (kept alive only while hosting is online, since that stream itself is null otherwise)
/// forwards every roster the sync manager moves through as one of these.
class OcptHostingPresenceChangedEvent extends OcptHostingEvent {
  /// The presence roster just reported, or null when nobody (not even this replica) is left in it.
  final OcptPresenceRoster? presenceRoster;

  /// Class constructor
  const OcptHostingPresenceChangedEvent(this.presenceRoster);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, presenceRoster];
}

/// Report that the "Hébergement" switch was toggled: [start] is the value it was set to — true to
/// start hosting the current project, false to stop it.
class OcptHostingStartStopRequestedEvent extends OcptHostingEvent {
  /// Whether hosting should start (true) or stop (false).
  final bool start;

  /// The name the person gave this device when the page asked for it before starting, or null when
  /// they had already given one, chose `Later` or are stopping.
  final String? deviceName;

  /// Class constructor
  const OcptHostingStartStopRequestedEvent({required this.start, this.deviceName});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, start, deviceName];
}

/// Report that the "Réhéberger ce projet au démarrage" checkbox was toggled to [value].
class OcptHostingAutoRestartChangedEvent extends OcptHostingEvent {
  /// The checkbox's own new value.
  final bool value;

  /// Class constructor
  const OcptHostingAutoRestartChangedEvent({required this.value});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, value];
}

/// Report that the "Réconcilier amont…" action was run, with the invite text typed or pasted into
/// the panel's own inline field.
class OcptHostingReconcileRequestedEvent extends OcptHostingEvent {
  /// The invite text to parse as an `ocpt://join` link, exactly as typed.
  final String inviteText;

  /// Class constructor
  const OcptHostingReconcileRequestedEvent(this.inviteText);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, inviteText];
}

/// Report that the panel has shown `OcptHostingState.reconcileOutcome`'s own result line (or
/// `OcptHostingState.reconcileInviteInvalid`'s own message), so the bloc clears both and a later
/// rebuild doesn't show them again — the same one-shot-notice shape `OcptSharingBloc`'s own
/// `OcptSharingPairingErrorDismissedEvent` already follows.
class OcptHostingReconcileDismissedEvent extends OcptHostingEvent {
  /// Class constructor
  const OcptHostingReconcileDismissedEvent();
}

/// Report that the hosting panel's own address dropdown picked a different advertised address —
/// [address] is one of `OcptHostingState.availableAddresses`. This never restarts hosting: the
/// socket already binds every interface (`InternetAddress.anyIPv4`), so only what the QR codes
/// encode changes.
class OcptHostingAdvertisedAddressChangedEvent extends OcptHostingEvent {
  /// The address just picked.
  final String address;

  /// Class constructor
  const OcptHostingAdvertisedAddressChangedEvent(this.address);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, address];
}

/// Report that the hosting panel's own port field was applied — [port] is what
/// `OcptRelayHostManager.startHosting` re-binds to, unlike an advertised address change, since the
/// socket itself has to be re-bound to move off the port it is already listening on.
class OcptHostingPortChangeRequestedEvent extends OcptHostingEvent {
  /// The port to bind.
  final int port;

  /// Class constructor
  const OcptHostingPortChangeRequestedEvent(this.port);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, port];
}

/// Report that the hosting panel's own QR-kind segmented button picked [kind].
class OcptHostingQrKindChangedEvent extends OcptHostingEvent {
  /// The QR kind just picked.
  final OcptHostingQrKind kind;

  /// Class constructor
  const OcptHostingQrKindChangedEvent(this.kind);

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, kind];
}

/// Request re-reading `OcptRelayHostManager.availableLanAddresses` — the hosting panel's own
/// address dropdown dispatches this on becoming visible, so a network switch (a Wi-Fi hop, a cable
/// plugged in) since the screen last loaded is re-detected without hosting having to restart.
class OcptHostingAddressesRefreshRequestedEvent extends OcptHostingEvent {
  /// Class constructor
  const OcptHostingAddressesRefreshRequestedEvent();
}
