// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What an alert's row looked like when the alert was read: the device that first wrote it, and
/// the values the rules compared, as the row holds them (a name, an e-mail address, a town, an
/// amount in cents).
class OcptConsistencyRowDetail extends Equatable {
  /// The device that first wrote the row, or the empty string when none is known.
  final String creatorDeviceId;

  /// The values the rules read, by field name, as the row holds them.
  final Map<String, String> fields;

  /// Class constructor
  const OcptConsistencyRowDetail({required this.creatorDeviceId, required this.fields});

  /// Get what tells two details apart.
  @override
  List<Object?> get props => [creatorDeviceId, fields];
}

/// Everything a project's consistency alerts say at one moment: the alerts, where their objects
/// stand, and the fingerprint of the rows they were read from.
///
/// Computed from the rows, never stored: a screen keeps the [fingerprint] and asks again, and is
/// answered only when it changed.
class OcptConsistencyReport extends Equatable {
  /// What the rows the alerts were read from looked like: equal fingerprints, equal reports.
  final String fingerprint;

  /// Every alert not dismissed, in a stable order.
  final List<OcptConsistencyAlert> alerts;

  /// Where the objects the alerts name stand, by `ocptPlaceKey`.
  final Map<String, OcptObjectPlace> places;

  /// What the rows the alerts name looked like, by `ocptPlaceKey`: who created each and the values
  /// the rules compared.
  final Map<String, OcptConsistencyRowDetail> details;

  /// The ISO 4217 code of the currency the project counts in.
  final String currencyCode;

  /// Whether the project is paired with a relay: a project that is not has no alert, and no
  /// screen offers any.
  final bool isPaired;

  /// Get how many alerts each production mode shows.
  Map<OcptWorkspaceMode, int> get countsByMode => {
    for (final mode in OcptWorkspaceMode.values)
      if (alertsOf(mode).isNotEmpty) mode: alertsOf(mode).length,
  };

  /// Class constructor
  const OcptConsistencyReport({
    required this.fingerprint,
    required this.alerts,
    required this.places,
    this.details = const {},
    this.isPaired = true,
    this.currencyCode = 'EUR',
  });

  /// Get the alerts shown in [mode].
  List<OcptConsistencyAlert> alertsOf(OcptWorkspaceMode mode) => [
    for (final alert in alerts)
      if (alert.modes.contains(mode)) alert,
  ];

  /// Get what tells two reports apart.
  @override
  List<Object?> get props => [fingerprint, alerts, details, isPaired, currencyCode];
}
