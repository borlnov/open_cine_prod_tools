// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why the production mode's selection moved last.
enum OcptProductionSelectionCause {
  /// Nothing moved it yet.
  none,

  /// The person picked a task or a milestone.
  selected,

  /// A task or a milestone was just created and is selected.
  created,

  /// A task or a milestone was asked to be brought into view, from a conflict or an alert.
  revealed,

  /// The selection was dropped: what it named is gone, or the data was replaced.
  reconciled;

  /// Tell whether the views unfold and scroll to what was selected.
  bool get bringsIntoView => this == created || this == revealed;
}
