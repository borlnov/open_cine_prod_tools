// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';

/// What a list, a tree or a view that shows the object of a request has to scroll into view, handed
/// by `OcptObjectRevealHost` once the mode selected the object.
///
/// Two tickets are never equal, even for the same request: a user sending the same `Go to the
/// object` twice means to be taken there twice, so a ticket is told apart by identity.
class OcptRevealTicket {
  /// The request the ticket comes from.
  final OcptConflictGoToRequest request;

  /// Get the rows to bring into view, the object itself first and the objects that contain it
  /// after, as `(table name, row id)`: a list that does not show the object shows the nearest
  /// container it does show.
  List<(String, String)> get candidates {
    final steps = request.liveStepsInnermostFirst;
    final own = (request.tableName, request.rowId);
    final candidates = <(String, String)>[];
    if (steps.isEmpty || steps.first.tableName != own.$1 || steps.first.rowId != own.$2) {
      candidates.add(own);
    }
    for (final step in steps) {
      candidates.add((step.tableName, step.rowId));
    }

    return candidates;
  }

  /// Class constructor
  const OcptRevealTicket({required this.request});
}
