// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';

/// Thrown inside the transaction of a decision by a column coupled with the one decided, when it
/// refuses the decision: the transaction rolls back, and the caller answers [outcome].
class OcptConflictGroupRefused implements Exception {
  /// What the refusing column answered.
  final OcptConflictResolveOutcome outcome;

  /// Class constructor
  const OcptConflictGroupRefused(this.outcome);
}
