// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_bloc/flutter_bloc.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_notes_card.dart';

import '../../widgets/ocpt_caret_typing_test_doubles.dart';
import 'resources_mode_scenarios_test_doubles.dart';

/// Run the tests of typing in a long text of the resources while another device writes it.
void main() {
  final harness = ResourcesScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a person whose notes are the long text under test, and answer what the
  /// scenarios need to drive it.
  Future<CaretTypingHooks> prepare(WidgetTester tester) async {
    final personId = await harness.seedPerson('Alice');
    await harness.mount(tester);
    await harness.tap(tester, find.text('Alice'));
    final notes = find.descendant(
      of: find.byType(OcptResourcesNotesCard),
      matching: find.byType(TextField),
    );
    final bloc = BlocProvider.of<OcptResourcesBloc>(
      tester.element(find.byType(OcptResourcesNotesCard)),
    );

    return CaretTypingHooks(
      field: () => notes,
      peerWrites: (text) async {
        await tester.runAsync(() async {
          await harness.database.customStatement('UPDATE people SET notes = ? WHERE id = ?', [
            text,
            personId,
          ]);
          await harness.database.customStatement(
            'INSERT OR REPLACE INTO row_field_versions '
            '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
            [
              'people',
              personId,
              'notes',
              1000000 + DateTime.now().microsecondsSinceEpoch % 1000,
              'peer',
            ],
          );
        });
        var isRead = false;
        unawaited(
          bloc.reload({OcptResourcesReloadScope.snapshot}).whenComplete(() => isRead = true),
        );
        await harness.pumpUntil(tester, () => isRead);
      },
      flush: () async {
        var isFlushed = false;
        unawaited(bloc.flushAllPendingWrites().whenComplete(() => isFlushed = true));
        await harness.pumpUntil(tester, () => isFlushed);
      },
      stored: () async => (await tester.runAsync(
        () => harness.database
            .customSelect(
              'SELECT notes AS v FROM people WHERE id = ?',
              variables: [Variable<String>(personId)],
            )
            .getSingle(),
      ))!.read<String>('v'),
      openConflicts: () async => (await tester.runAsync(() async {
        final rows = await harness.database.select(harness.database.ocptSyncConflictsTable).get();

        return rows.where((row) => row.kind == OcptSyncConflictKind.fieldOverwritten).length;
      }))!,
      settle: () => tester.pump(const Duration(milliseconds: 50)),
    );
  }

  testWidgets('a text another device wrote while nobody typed keeps the caret and the keystrokes', (
    tester,
  ) async {
    await expectConflictFreeTyping(tester, await prepare(tester));
  });

  testWidgets(
    'a text another device wrote over a typed one leaves it, the caret and the conflict',
    (tester) async {
      await expectConflictingTyping(tester, await prepare(tester));
    },
  );
}
