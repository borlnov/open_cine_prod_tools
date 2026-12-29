// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// The number of modes the bottom bar of a phone shows before `More`.
const ocptPhoneBarModeCount = 4;

/// The order of the modes on a phone while none has been chosen.
const ocptClassicPhoneModeOrder = <OcptWorkspaceMode>[
  OcptWorkspaceMode.screenplay,
  OcptWorkspaceMode.schedule,
  OcptWorkspaceMode.onSet,
  OcptWorkspaceMode.production,
  OcptWorkspaceMode.breakdown,
  OcptWorkspaceMode.shotList,
  OcptWorkspaceMode.resources,
  OcptWorkspaceMode.budget,
];

/// Get the order of every mode on a phone from the [stored] one, null when none is stored.
///
/// The stored modes come first, once each, then the ones it does not name in the classic order, so
/// that no mode can be lost.
List<OcptWorkspaceMode> ocptPhoneModeOrderOf(List<OcptWorkspaceMode>? stored) =>
    <OcptWorkspaceMode>{
      ...?stored,
      ...ocptClassicPhoneModeOrder,
      ...OcptWorkspaceMode.values,
    }.toList(growable: false);
