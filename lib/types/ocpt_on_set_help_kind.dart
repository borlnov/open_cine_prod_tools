// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';

/// What the second page of the help of the on-set mode says to a role: the roles that see the same
/// thing of a take are grouped, so that the help has four wordings and not seven.
enum OcptOnSetHelpKind {
  /// The script supervisor: times the take, gives the verdict, circles it.
  scriptSupervisor,

  /// The director: starts the timer, reads the verdicts given, circles the take kept.
  director,

  /// The director of photography and the sound: give a verdict on the file of their own devices.
  devices,

  /// The production, the hair, make-up and costume and the set and props: judge no take.
  trades;

  /// Tell whether the role decides which shot is the one being shot.
  bool get designates => this == scriptSupervisor || this == director;

  /// Get what the help says to [role].
  static OcptOnSetHelpKind of(OcptOnSetRole role) => switch (role) {
    OcptOnSetRole.scriptSupervisor => scriptSupervisor,
    OcptOnSetRole.director => director,
    OcptOnSetRole.cinematographer || OcptOnSetRole.sound => devices,
    OcptOnSetRole.production ||
    OcptOnSetRole.hairMakeUpCostume ||
    OcptOnSetRole.setAndProps => trades,
  };
}
