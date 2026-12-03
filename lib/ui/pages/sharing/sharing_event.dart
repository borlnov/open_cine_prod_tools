// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events handled by `OcptSharingBloc`.
sealed class OcptSharingEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptSharingEvent();
}

/// Report that the "Pair and create on the relay" action was pressed, with the relay address and
/// the enrolment secret typed into the ① Configure form.
class OcptSharingPairRequestedEvent extends OcptSharingEvent {
  /// The relay address the user typed, already parsed — the page validates it is a well-formed
  /// URI before dispatching this event, since the bloc has no `Tr` to word a validation error with.
  final Uri relayBaseUri;

  /// The instance-wide enrolment secret the user typed.
  final String enrolmentSecret;

  /// The name the person gave this device when the page asked for it first, or null when they had
  /// already given one or chose `Later`.
  final String? deviceName;

  /// Class constructor
  const OcptSharingPairRequestedEvent({
    required this.relayBaseUri,
    required this.enrolmentSecret,
    this.deviceName,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, relayBaseUri, enrolmentSecret, deviceName];
}

/// Report that the user confirmed, through `OcptConfirmDialog` (opened by the page, never by the
/// footer button itself), stopping sharing this project.
class OcptSharingUnpairConfirmedEvent extends OcptSharingEvent {
  /// Class constructor
  const OcptSharingUnpairConfirmedEvent();
}

/// Report that the page has shown `OcptSharingState.pairingFailed`'s own snack bar, so the bloc
/// clears the flag and a later rebuild doesn't show it again — the same one-shot-notice shape
/// `OcptEditorBloc`'s own `hasSaveError`/`ioNotice` already follow.
class OcptSharingPairingErrorDismissedEvent extends OcptSharingEvent {
  /// Class constructor
  const OcptSharingPairingErrorDismissedEvent();
}

/// Report that the page stored a name for this device through another path than pairing (starting
/// to host), so the bloc stops reporting the name as missing.
class OcptSharingDeviceNameStoredEvent extends OcptSharingEvent {
  /// Class constructor
  const OcptSharingDeviceNameStoredEvent();
}
