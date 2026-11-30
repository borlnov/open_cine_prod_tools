// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_free_row_id.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_reconcile_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_role_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';

/// The id of the episode the roles are linked to.
const _screenplayId = 'screenplay-1';

/// Run the scenarios of a link whose deterministic id a row of another pair holds.
void main() {
  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: _screenplayId,
            title: 'Title',
            fountainText: const Value(''),
            updatedAt: DateTime.utc(2026),
          ),
        );
    for (final id in ['role-a', 'role-b']) {
      await database
          .into(database.ocptRolesTable)
          .insert(OcptRolesTableCompanion.insert(id: id, name: id, kind: OcptRoleKind.speaking));
    }
  });

  tearDown(() => database.close());

  test('the episode link of a pair is created under another id when its own is held', () async {
    // The link of role B, re-pointed in place onto role A by a merge, keeps B's id.
    final heldId = ocptDeterministicRoleEpisodeId(roleId: 'role-b', screenplayId: _screenplayId);
    await database
        .into(database.ocptRoleEpisodesTable)
        .insert(
          OcptRoleEpisodesTableCompanion.insert(
            id: heldId,
            roleId: 'role-a',
            screenplayId: _screenplayId,
          ),
        );

    // Role B is in the episode again: the id of its pair is held by the row that names A.
    await OcptRoleIndexReconcileOps.ensureEpisodeLink(
      database: database,
      roleId: 'role-b',
      screenplayId: _screenplayId,
      stamps: null,
    );

    final rows = await database.select(database.ocptRoleEpisodesTable).get();
    expect(rows, hasLength(2));
    expect(rows.where((row) => row.roleId == 'role-b' && !row.isDeleted), hasLength(1));
    expect(rows.map((row) => row.id).toSet(), hasLength(2));
  });

  test('the generations are the same for the same rows', () async {
    final first = await OcptFreeRowId.roleEpisode(
      database: database,
      roleId: 'role-a',
      screenplayId: _screenplayId,
    );
    await database
        .into(database.ocptRoleEpisodesTable)
        .insert(
          OcptRoleEpisodesTableCompanion.insert(
            id: first,
            roleId: 'role-b',
            screenplayId: _screenplayId,
          ),
        );
    final second = await OcptFreeRowId.roleEpisode(
      database: database,
      roleId: 'role-a',
      screenplayId: _screenplayId,
    );
    final again = await OcptFreeRowId.roleEpisode(
      database: database,
      roleId: 'role-a',
      screenplayId: _screenplayId,
    );

    expect(second, isNot(first));
    expect(again, second);
  });
}
