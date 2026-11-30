// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_allowance.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_commitment.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_revenue.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_edit_bases.dart';

/// Run the guard over every bases helper of the budget dialogs: each key is a JSON key of its row.
void main() {
  late OcptProjectDatabase database;

  setUp(() => database = OcptProjectDatabase.memory());

  tearDown(() => database.close());

  /// Expect every key of [bases] to be a key of [json].
  void expectRowKeys(Map<String, Object?> bases, Map<String, Object?> json) {
    for (final key in bases.keys) {
      expect(json.containsKey(key), isTrue, reason: '$key is no key of the row JSON');
    }
  }

  test('every budget dialog bases map uses the JSON keys of its row', () async {
    await database
        .into(database.ocptBudgetAccountsTable)
        .insert(
          OcptBudgetAccountsTableCompanion.insert(id: 'a', code: const Value('c'), label: 'l'),
        );
    await database
        .into(database.ocptBudgetResourcesTable)
        .insert(OcptBudgetResourcesTableCompanion.insert(id: 'r', label: 'l'));
    await database
        .into(database.ocptBudgetRevenuesTable)
        .insert(OcptBudgetRevenuesTableCompanion.insert(id: 'v', date: DateTime(2026), label: 'l'));
    await database
        .into(database.ocptBudgetSharesTable)
        .insert(OcptBudgetSharesTableCompanion.insert(id: 's', label: 'l'));
    await database
        .into(database.ocptBudgetAllowancesTable)
        .insert(OcptBudgetAllowancesTableCompanion.insert(id: 'w'));
    await database
        .into(database.ocptBudgetCommitmentsTable)
        .insert(OcptBudgetCommitmentsTableCompanion.insert(id: 'c', label: 'l', accountId: 'a'));
    await database
        .into(database.ocptBudgetEntriesTable)
        .insert(OcptBudgetEntriesTableCompanion.insert(id: 'e', date: DateTime(2026), label: 'l'));

    expectRowKeys(
      ocptBudgetResourceBases(
        OcptBudgetResource.fromRow(
          await database.select(database.ocptBudgetResourcesTable).getSingle(),
        ),
      ),
      (await database.select(database.ocptBudgetResourcesTable).getSingle()).toJson(),
    );
    expectRowKeys(
      ocptBudgetRevenueBases(
        OcptBudgetRevenue.fromRow(
          await database.select(database.ocptBudgetRevenuesTable).getSingle(),
        ),
      ),
      (await database.select(database.ocptBudgetRevenuesTable).getSingle()).toJson(),
    );
    expectRowKeys(
      ocptBudgetShareBases(
        OcptBudgetShare.fromRow(await database.select(database.ocptBudgetSharesTable).getSingle()),
      ),
      (await database.select(database.ocptBudgetSharesTable).getSingle()).toJson(),
    );
    expectRowKeys(
      ocptBudgetAllowanceBases(
        OcptBudgetAllowance.fromRow(
          await database.select(database.ocptBudgetAllowancesTable).getSingle(),
        ),
      ),
      (await database.select(database.ocptBudgetAllowancesTable).getSingle()).toJson(),
    );
    expectRowKeys(
      ocptBudgetCommitmentBases(
        OcptBudgetCommitment.fromRow(
          await database.select(database.ocptBudgetCommitmentsTable).getSingle(),
        ),
      ),
      (await database.select(database.ocptBudgetCommitmentsTable).getSingle()).toJson(),
    );
    expectRowKeys(
      ocptBudgetEntryBases(
        OcptBudgetEntry.fromRow(await database.select(database.ocptBudgetEntriesTable).getSingle()),
      ),
      (await database.select(database.ocptBudgetEntriesTable).getSingle()).toJson(),
    );
  });
}
