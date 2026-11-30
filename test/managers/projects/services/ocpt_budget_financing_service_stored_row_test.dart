// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_financing_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_quote_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource_form_fields.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_group_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_status.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the counterpart line following the stored resource, not the dialog's fields.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> me() async => 'me';
  final quote = OcptBudgetQuoteService(logger: const SilentLogger(), deviceId: me);
  final service = OcptBudgetFinancingService(
    logger: const SilentLogger(),
    deviceId: me,
    quoteService: quote,
  );

  late OcptProjectDatabase database;
  late String account;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    account = await quote.createAccount(database: database, label: 'Crew').valueOrFail;
  });

  tearDown(() => database.close());

  OcptBudgetResourceFormFields fields(
    OcptBudgetResourceGroupKind kind, {
    int amountCents = 1000,
    String notes = '',
    String label = 'Loan',
  }) => OcptBudgetResourceFormFields(
    groupKind: kind,
    personId: null,
    label: label,
    amountCents: amountCents,
    status: OcptBudgetResourceStatus.pending,
    isReimbursable: false,
    notes: notes,
    accountId: account,
  );

  /// Make the peer own the columns of the resource, as a pulled change would.
  Future<void> peerWrites(String id, Map<String, Object> values) async {
    for (final entry in values.entries) {
      await database.customStatement('UPDATE budget_resources SET ${entry.key} = ? WHERE id = ?', [
        entry.value,
        id,
      ]);
    }
    await database.batch(
      (batch) => batch.insertAllOnConflictUpdate(database.ocptRowFieldVersionsTable, [
        for (final column in values.keys)
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'budget_resources',
            rowId: id,
            columnName: _dart(column),
            version: 900,
            deviceId: 'peer',
          ),
      ]),
    );
  }

  Future<List<OcptBudgetLineRow>> liveLines() => (database.select(
    database.ocptBudgetLinesTable,
  )..where((t) => t.isDeleted.equals(false))).get();

  Future<void> editNotes(String id, OcptBudgetResourceFormFields shown, String notes) =>
      ocptRunWithEditBases(
        {
          ('budget_resources', id): {
            'groupKind': shown.groupKind,
            'amountCents': shown.amountCents,
            'label': shown.label,
            'notes': shown.notes,
          },
        },
        () => service
            .writeResourceFields(
              database: database,
              resourceId: id,
              fields: OcptBudgetResourceFormFields(
                groupKind: shown.groupKind,
                personId: shown.personId,
                label: shown.label,
                amountCents: shown.amountCents,
                status: shown.status,
                isReimbursable: shown.isReimbursable,
                notes: notes,
                accountId: shown.accountId,
              ),
            )
            .okOrFail,
      );

  test('the counterpart line follows the amount a peer set, not the dialog one', () async {
    final shown = fields(OcptBudgetResourceGroupKind.inKind);
    final id = await service
        .createResourceWithFields(database: database, fields: shown)
        .valueOrFail;
    await peerWrites(id, {'amount_cents': 5000});

    await editNotes(id, shown, 'typed');

    final stored = await (database.select(database.ocptBudgetResourcesTable)).getSingle();
    expect(stored.amountCents, 5000);
    expect((await liveLines()).single.unitAmountCents, 5000);
  });

  test('a peer who made the resource a subsidy keeps no line whatever the dialog shows', () async {
    final shown = fields(OcptBudgetResourceGroupKind.inKind);
    final id = await service
        .createResourceWithFields(database: database, fields: shown)
        .valueOrFail;
    await peerWrites(id, {'group_kind': 'subsidy'});

    await editNotes(id, shown, 'typed');

    expect(await liveLines(), isEmpty);
  });

  test(
    'a peer who made the resource in kind gets its line even if the dialog shows a subsidy',
    () async {
      final shown = fields(OcptBudgetResourceGroupKind.subsidy);
      final id = await service
          .createResourceWithFields(database: database, fields: shown)
          .valueOrFail;
      await peerWrites(id, {'group_kind': 'inKind'});

      await editNotes(id, shown, 'typed');

      final lines = await liveLines();
      expect(lines, hasLength(1));
      expect(lines.single.inKindResourceId, id);
    },
  );
}

/// Get the Dart spelling of the SQL column name [sql], as a stamp spells it.
String _dart(String sql) {
  final words = sql.split('_');

  return words.first + words.skip(1).map((w) => w[0].toUpperCase() + w.substring(1)).join();
}
