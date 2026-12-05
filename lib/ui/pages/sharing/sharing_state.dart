// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';

/// The state of `OcptSharingBloc`.
///
/// The page's two states are one screen reading a single fact: whether [invite] is null. Null is ①
/// Configure — the project has never been paired, or was unpaired since — and non-null is ② Invite,
/// everything the QR and the connection card render coming straight off it.
class OcptSharingState extends BlocStateForMixin<OcptSharingState> {
  /// Whether the project's own pairing is still being loaded from the database and secure storage.
  final bool isLoading;

  /// The current project's display name, shown in the page's own title — `""` while [isLoading],
  /// never actually rendered then (the page shows a spinner instead, exactly as
  /// `OcptProjectSettingsState.currencyCode`'s own doc comment describes its own placeholder).
  final String projectName;

  /// The current project's relay invite, or null while it is not paired.
  final OcptRelayInvite? invite;

  /// Whether a "Pair and create on the relay" submission is in flight.
  final bool isPairing;

  /// Whether the last pairing attempt failed — cleared the moment a new one starts.
  ///
  /// A bare flag rather than the raised exception's own message: this bloc has no `Tr` to word one
  /// with (`docs/architecture/foundations.md`), so the page reads this and shows its own generic,
  /// localized wording.
  final bool pairingFailed;

  /// Whether no name is stored for this device yet, which the page asks for before it pairs.
  final bool isDeviceNameMissing;

  /// Whether the system's secure storage can keep the project's token: when false, the page shows
  /// a card saying sharing cannot work on this device instead of its forms.
  final bool isSecureStorageAvailable;

  /// Class constructor
  const OcptSharingState({
    required this.isLoading,
    required this.projectName,
    required this.invite,
    required this.isPairing,
    required this.pairingFailed,
    required this.isDeviceNameMissing,
    this.isSecureStorageAvailable = true,
  });

  /// The initial state, shown for the brief moment before the load completes.
  const OcptSharingState.init()
    : isLoading = true,
      projectName = "",
      invite = null,
      isPairing = false,
      pairingFailed = false,
      isDeviceNameMissing = false,
      isSecureStorageAvailable = true;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [invite] legitimately goes back to null once the project is unpaired, so it has its own
  /// [forceInviteValue] flag rather than a bare nullable parameter, which could never tell "leave
  /// it alone" apart from "clear it" — exactly the reasoning `OcptProjectSettingsState`'s own
  /// `forceScreenplayLanguageValue` already follows.
  @override
  OcptSharingState copyWith({
    bool? isLoading,
    String? projectName,
    OcptRelayInvite? invite,
    bool forceInviteValue = false,
    bool? isPairing,
    bool? pairingFailed,
    bool? isDeviceNameMissing,
    bool? isSecureStorageAvailable,
  }) => OcptSharingState(
    isLoading: isLoading ?? this.isLoading,
    projectName: projectName ?? this.projectName,
    invite: invite ?? (forceInviteValue ? null : this.invite),
    isPairing: isPairing ?? this.isPairing,
    pairingFailed: pairingFailed ?? this.pairingFailed,
    isDeviceNameMissing: isDeviceNameMissing ?? this.isDeviceNameMissing,
    isSecureStorageAvailable: isSecureStorageAvailable ?? this.isSecureStorageAvailable,
  );

  /// Copy this state as loaded for the project called [projectName], with the [invite] already
  /// held, if any.
  OcptSharingState copyToLoaded({
    required String projectName,
    required OcptRelayInvite? invite,
    required bool isDeviceNameMissing,
    bool isSecureStorageAvailable = true,
  }) => copyWith(
    isLoading: false,
    isSecureStorageAvailable: isSecureStorageAvailable,
    isDeviceNameMissing: isDeviceNameMissing,
    projectName: projectName,
    invite: invite,
    forceInviteValue: invite == null,
  );

  /// Get this state knowing a name is stored for this device now.
  OcptSharingState copyWithDeviceNameKnown() => copyWith(isDeviceNameMissing: false);

  /// Copy this state with a pairing under way and the previous failure forgotten.
  OcptSharingState copyWithPairing() => copyWith(isPairing: true, pairingFailed: false);

  /// Copy this state with the pairing ended on a failure.
  OcptSharingState copyWithPairingFailed() => copyWith(isPairing: false, pairingFailed: true);

  /// Copy this state with the pairing done, [invite] being what it produced.
  OcptSharingState copyWithPaired({required OcptRelayInvite? invite}) =>
      copyWith(isPairing: false, invite: invite);

  /// Copy this state with the invite cleared.
  OcptSharingState copyWithInviteCleared() => copyWith(forceInviteValue: true);

  /// Copy this state with the failure dismissed.
  OcptSharingState copyWithFailureDismissed() => copyWith(pairingFailed: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isLoading,
    projectName,
    invite,
    isPairing,
    pairingFailed,
    isDeviceNameMissing,
    isSecureStorageAvailable,
  ];
}
