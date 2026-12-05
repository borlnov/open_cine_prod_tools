// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The fact that a scene was folded into another: schema version 6's addition, so that a row
/// another replica writes later under a scene that no longer is one follows the scene that took
/// its place.
///
/// Two replicas that each minted a scene for one heading end up folded into the one with the lowest
/// id (`OcptSceneIndexMergeOps.mergeScene`); a replica that has not yet seen the fold may keep
/// writing under the folded scene. One row per folded scene, written by the fold alone in the
/// transaction that folds, and **grow-only**: nothing ever updates or tombstones it
/// (`isDeleted` is carried only because a synchronised table is the one that has it). The engine
/// reads it to re-point such a row onto the survivor, following chains of folds, and **never** by
/// heading: a scene a person deleted, or that was cut from the text, was never folded and moves
/// nothing.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: a fold is a
/// fact of the history of the scene ids, and restoring a version taken before it must not make
/// another replica's late rows lose the way to the survivor.
@DataClassName('OcptSceneFoldRow')
class OcptSceneFoldsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSceneFoldsTable}
  @override
  String get tableName => 'scene_folds';

  /// Get the id of the scene that was folded away.
  TextColumn get sceneId => text()();

  /// Get the id of the scene it was folded into.
  TextColumn get survivorId => text()();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {sceneId};
}
