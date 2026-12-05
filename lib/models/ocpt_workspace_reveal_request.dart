// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';

/// What a mode being switched to should land on, handed over by the mode asking for the switch.
///
/// A mode switch normally lands wherever the target mode's own default is. This is the exception:
/// a mode that sends the user somewhere *for a reason* — the breakdown's `Open in Resources`, which
/// means "this very element, over there" — says so with one of these, carried by
/// `OcptWorkspaceModeSelectedEvent` and held in `OcptWorkspaceState` until the mode that was opened
/// consumes it.
///
/// `OcptWorkspaceBloc` never reads inside one: it transports the request and clears it, which keeps
/// it about *which mode is active* and nothing about a mode's own content (ADR 0006). Only the mode
/// that recognizes its own subtype acts on it, and a mode handed a subtype it doesn't know simply
/// ignores it.
///
/// It is deliberately **one-shot**: consumed on the first load of the mode it opened, so returning
/// to that mode later — or the reload a project version preview triggers — lands on the mode's own
/// default again rather than re-revealing something the user has since navigated away from.
sealed class OcptWorkspaceRevealRequest extends Equatable {
  /// Class constructor
  const OcptWorkspaceRevealRequest();

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [];
}

/// Ask the resources mode to open [tab] with the record [recordId] names already selected, so its
/// sheet is what the centre shows.
///
/// [recordId] is read against [tab]'s own catalogue: a person id on [OcptResourcesTab.people], a
/// role id on [OcptResourcesTab.roles], a **location** id on [OcptResourcesTab.locations] and an
/// element id on [OcptResourcesTab.elements]. A set has no sheet of its own — it lives in the sets
/// card of the location that holds it — so revealing a set means revealing that location, and it is
/// the asking mode's job to resolve `OcptSet.locationId` before building this.
final class OcptResourcesRevealRequest extends OcptWorkspaceRevealRequest {
  /// The tab to open.
  final OcptResourcesTab tab;

  /// The id of the record to select in [tab]'s own catalogue, or null to open [tab] with nothing
  /// selected on it — the asking mode having a tab to name and no record to name on it.
  ///
  /// An id that names nothing in the catalogue (a row tombstoned since the request was built) is
  /// read exactly like null: the mode never shows a sheet for a record it cannot find.
  final String? recordId;

  /// Class constructor
  const OcptResourcesRevealRequest({required this.tab, this.recordId});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptResourcesRevealRequest(tab: $tab, recordId: $recordId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, tab, recordId];
}

/// Ask the shot list mode to open its **floor plans** centre view on sequence [sceneId], its own
/// set tab [setId] already selected — the Resources location sheet's own `Open in shot list`: a
/// floor plan belongs to the Resources set, so "open it" means landing on the very sequence and
/// tab that show it, not a sheet of its own.
///
/// [sceneId] is the **first** sequence [setId] is linked to, in screenplay order (episode order,
/// then scene order) — the asking mode (`OcptLocationsService.firstLinkedSceneOf`) resolves it,
/// since a set may be linked to several sequences and even several episodes at once, and this
/// request only ever names the one the shot list lands on. An id naming a sequence or a set no
/// longer live reads the same as [OcptResourcesRevealRequest]'s own dangling
/// `recordId`: the mode opens on its own default instead.
final class OcptShotListRevealRequest extends OcptWorkspaceRevealRequest {
  /// The id of the sequence (`scenes.id`) to select — [setId]'s own first linked one.
  final String sceneId;

  /// The id of the Resources set whose floor plan to show, already linked to [sceneId].
  final String setId;

  /// Class constructor
  const OcptShotListRevealRequest({required this.sceneId, required this.setId});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptShotListRevealRequest(sceneId: $sceneId, setId: $setId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, sceneId, setId];
}

/// Ask the screenplay mode to move the caret to the passage of the conflict card that holds the
/// row [conflictId], once its text is loaded: the conflicts tab's `Go to the passage` on a card of
/// another episode or of another mode, which has to switch to the screenplay (and to the card's
/// episode) before there is a passage to go to.
///
/// [conflictId] is the id of any row of the card, which the mode finds among the conflicts it
/// reads; an id that names no card any more (decided and gone since) opens the mode on its own
/// default, as a dangling record id does for [OcptResourcesRevealRequest].
final class OcptScreenplayRevealRequest extends OcptWorkspaceRevealRequest {
  /// The id of a row of the card whose passage to go to.
  final String conflictId;

  /// Class constructor
  const OcptScreenplayRevealRequest({required this.conflictId});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScreenplayRevealRequest(conflictId: $conflictId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, conflictId];
}

/// Ask the mode that edits an object to select it, and the field of it a conflict is about, once
/// it is loaded: the conflicts tab's `Go to the object` on a card of another mode.
///
/// A mode that does not select objects by this request yet ignores it, and opens on its own
/// default, as for any request it does not know.
final class OcptObjectRevealRequest extends OcptWorkspaceRevealRequest {
  /// The object, and the field of it, to bring into view.
  final OcptConflictGoToRequest request;

  /// Class constructor
  const OcptObjectRevealRequest({required this.request});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptObjectRevealRequest(request: $request)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, request];
}
