// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_role_id.dart';

/// The deterministic id a new link row gets, passed over for the next generation when a row of
/// another pair already holds it.
///
/// A service looks the pair up before it creates it, so an id that is taken at this point belongs
/// to a row of another pair: one that was re-pointed in place (`mergeRole`, a scene fold) and kept
/// the id it was minted under. Creating the pair's own id would fail on the primary key for ever.
/// The generations are read off the rows, so replicas that hold the same rows pick the same one.
abstract final class OcptFreeRowId {
  /// Get the id the link row of [tableName] between [parentIds] gets: its deterministic one, or
  /// the first generation of it no row of [tableName] holds.
  static Future<String> link({
    required OcptProjectDatabase database,
    required String tableName,
    required List<String> parentIds,
  }) => _firstFree(
    database: database,
    tableName: tableName,
    idOf: (generation) =>
        ocptDeterministicLinkId(tableName: tableName, parentIds: parentIds, generation: generation),
  );

  /// Get the id the `role_episodes` link of [roleId] to [screenplayId] gets, as [link] does.
  static Future<String> roleEpisode({
    required OcptProjectDatabase database,
    required String roleId,
    required String screenplayId,
  }) => _firstFree(
    database: database,
    tableName: 'role_episodes',
    idOf: (generation) => ocptDeterministicRoleEpisodeId(
      roleId: roleId,
      screenplayId: screenplayId,
      generation: generation,
    ),
  );

  /// Get the first id of [idOf], by generation, that no row of [tableName] holds.
  static Future<String> _firstFree({
    required OcptProjectDatabase database,
    required String tableName,
    required String Function(int generation) idOf,
  }) async {
    for (var generation = 0; ; generation++) {
      final id = idOf(generation);
      final taken = await database
          .customSelect(
            'SELECT 1 FROM "$tableName" WHERE id = ? LIMIT 1',
            variables: [Variable<String>(id)],
          )
          .get();
      if (taken.isEmpty) {
        return id;
      }
    }
  }
}
