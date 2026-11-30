// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// The tab whose catalogue holds the objects of each table the resources mode edits, by SQL name.
const _ocptResourcesTabByTable = <String, OcptResourcesTab>{
  'people': OcptResourcesTab.people,
  'person_positions': OcptResourcesTab.people,
  'person_skills': OcptResourcesTab.people,
  'person_unavailabilities': OcptResourcesTab.people,
  'roles': OcptResourcesTab.roles,
  'role_episodes': OcptResourcesTab.roles,
  'role_elements': OcptResourcesTab.roles,
  'role_candidates': OcptResourcesTab.roles,
  'locations': OcptResourcesTab.locations,
  'location_availabilities': OcptResourcesTab.locations,
  'sets': OcptResourcesTab.locations,
  'scene_sets': OcptResourcesTab.locations,
  'elements': OcptResourcesTab.elements,
};

/// The tab whose sheet shows the document that belongs to an object of the table the owner's table, or
/// null when no sheet does.
const _ocptResourcesTabByDocumentOwner = <String, OcptResourcesTab>{
  'people': OcptResourcesTab.people,
  'locations': OcptResourcesTab.locations,
  'elements': OcptResourcesTab.elements,
};

/// Get the tab of the resources mode that shows the object [tableName]/[rowId], or null when the
/// object is edited elsewhere. A document is shown on the sheet of the object it belongs to, which
/// [places] says; a tab is never named for an object [places] cannot place when it is a document.
OcptResourcesTab? ocptResourcesTabOfObject(
  String tableName,
  String rowId,
  Map<String, OcptObjectPlace> places,
) {
  if (tableName == 'assets') {
    final steps = places[ocptPlaceKey(tableName, rowId)]?.steps ?? const <OcptPlaceStep>[];
    for (final step in steps) {
      final tab = _ocptResourcesTabByDocumentOwner[step.tableName];
      if (tab != null) {
        return tab;
      }
    }

    return null;
  }

  return _ocptResourcesTabByTable[tableName];
}

/// Get the tabs of the resources mode that hold an object with an open conflict among [cards]:
/// what a dot on a tab says. [places] is where the objects stand.
Set<OcptResourcesTab> ocptResourcesTabsInConflict(
  Iterable<OcptFieldConflictCard> cards,
  Map<String, OcptObjectPlace> places,
) => {
  for (final card in cards)
    if (card.isOpen && card.mode == OcptWorkspaceMode.resources)
      ?ocptResourcesTabOfObject(card.tableName, card.rowId, places),
};

/// Get what the resources mode opens on to show the object [request] names: the tab of the nearest
/// live object that has a sheet (a set or a position shows on the sheet that holds it, a deleted
/// object on the sheet of the container it was in), or only the tab of the object when nothing
/// that holds it has a sheet, or null when the object is not edited in this mode at all.
OcptResourcesRevealRequest? ocptResourcesRevealOf(OcptConflictGoToRequest request) {
  for (final step in request.liveStepsInnermostFirst) {
    final tab = switch (step.tableName) {
      'people' => OcptResourcesTab.people,
      'roles' => OcptResourcesTab.roles,
      'locations' => OcptResourcesTab.locations,
      'elements' => OcptResourcesTab.elements,
      _ => null,
    };
    if (tab != null) {
      return OcptResourcesRevealRequest(tab: tab, recordId: step.rowId);
    }
  }

  final tab = ocptResourcesTabOfObject(request.tableName, request.rowId, {
    ocptPlaceKey(request.tableName, request.rowId): OcptObjectPlace(
      tableName: request.tableName,
      rowId: request.rowId,
      steps: request.steps,
    ),
  });

  return tab == null ? null : OcptResourcesRevealRequest(tab: tab);
}
