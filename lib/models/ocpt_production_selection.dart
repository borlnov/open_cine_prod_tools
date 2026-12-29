// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What the production mode has selected, whose sheet the inspector shows.
sealed class OcptProductionSelection extends Equatable {
  /// The id of the selected row.
  final String id;

  /// Class constructor
  const OcptProductionSelection(this.id);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id];
}

/// A selected task.
class OcptProductionTaskSelection extends OcptProductionSelection {
  /// Class constructor
  const OcptProductionTaskSelection(super.id);
}

/// A selected milestone.
class OcptProductionMilestoneSelection extends OcptProductionSelection {
  /// Class constructor
  const OcptProductionMilestoneSelection(super.id);
}
