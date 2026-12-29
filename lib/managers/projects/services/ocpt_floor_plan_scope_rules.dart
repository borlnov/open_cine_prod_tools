// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_scope.dart';

/// Which scopes a symbol of each floor plan layer may be placed at.
abstract final class OcptFloorPlanScopeRules {
  /// Throw an [ArgumentError] unless the scope [sceneId]/[shotId] derive is one [_allowedScopesOf]
  /// allows for [layer] — and, for a `set`/`props` symbol at shot scope specifically, unless
  /// [hasOverride] is true: that layer is never natively shot-scope, only ever a shot override of
  /// a scene-scope symbol. See `OcptFloorPlanService`'s doc comment for why this is
  /// the one place the scope invariant is checked.
  static void check({
    required String? sceneId,
    required String? shotId,
    required OcptFloorPlanLayer layer,
    required bool hasOverride,
  }) {
    final scope = ocptFloorPlanScopeOf(sceneId: sceneId, shotId: shotId);
    final allowed = _allowedScopesOf(layer);
    if (!allowed.contains(scope)) {
      throw ArgumentError(
        "A floor plan symbol's scope must be one of $allowed for layer $layer, but got $scope "
        "(sceneId: $sceneId, shotId: $shotId)",
      );
    }

    final isShotScopedSetOrProps =
        scope == OcptFloorPlanScope.shot &&
        (layer == OcptFloorPlanLayer.set || layer == OcptFloorPlanLayer.props);
    if (isShotScopedSetOrProps && !hasOverride) {
      throw ArgumentError(
        "A shot-scope symbol of layer $layer must be a shot override (overridesSymbolId) of a "
        "scene-scope symbol — it is never natively shot-scope",
      );
    }
  }

  /// Get the scopes [layer] may land in — the scope matrix `OcptFloorPlanSymbolsTable`'s own doc
  /// comment describes. A `switch` with no `default`: a sixth layer must be placed on one side or
  /// another here rather than silently landing in whichever branch happens to be listed last.
  ///
  /// **Shot scope for `set`/`props` is allowed here only as an override** —
  /// [check] is what turns that back into "a
  /// *non*-override shot-scope `set`/`props` symbol still throws", since this set alone cannot
  /// express "allowed, but only conditionally".
  static Set<OcptFloorPlanScope> _allowedScopesOf(OcptFloorPlanLayer layer) => switch (layer) {
    OcptFloorPlanLayer.set => const {
      OcptFloorPlanScope.set,
      OcptFloorPlanScope.scene,
      OcptFloorPlanScope.shot,
    },
    OcptFloorPlanLayer.cameras ||
    OcptFloorPlanLayer.characters ||
    OcptFloorPlanLayer.lights => const {OcptFloorPlanScope.shot},
    // A breakdown prop is placed for one sequence's own coverage and may be re-dressed for one
    // shot alone through a shot-scope override —
    // set scope stays out of reach, a prop is never shared by the whole Resources set.
    OcptFloorPlanLayer.props => const {OcptFloorPlanScope.scene, OcptFloorPlanScope.shot},
  };
}
