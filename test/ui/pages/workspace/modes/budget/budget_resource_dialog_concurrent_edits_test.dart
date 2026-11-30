// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_account_seed.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource_form_fields.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_edit_bases.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_financing_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// A router manager that only records the call: these bloc tests never navigate for real.
class _RecordingRouterManager extends OcptRouterManager {
  /// Ignore the pop: this double navigates nowhere.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// A minimal, three-entry seed used by every test that isn't about the seeding path itself, so
/// their own assertions aren't drowned in ten accounts.
const _smallSeed = [
  OcptBudgetAccountSeed(id: "seed-1", code: "1", label: "Poste one", simpleLabel: "P1"),
  OcptBudgetAccountSeed(id: "seed-2", code: "2", label: "Poste two", simpleLabel: "P2"),
  OcptBudgetAccountSeed(id: "seed-3", code: "3", label: "Poste three", simpleLabel: "P3"),
];

/// Run the tests of a financing resource dialog meeting another replica's write.
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_budget_financing_bloc_test_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();

    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Builds the mode bloc wired to the test project, seeded with [seed] (defaulting to
  /// [_smallSeed]).
  OcptBudgetBloc buildBloc({List<OcptBudgetAccountSeed> seed = _smallSeed}) => OcptBudgetBloc(
    seed: seed,
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: _RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
  );

  /// Builds the financing bloc of [modeBloc].
  OcptBudgetFinancingBloc buildFinancing(OcptBudgetBloc modeBloc) {
    final bloc = OcptBudgetFinancingBloc(modeBloc: modeBloc, projectsManager: projectsManager);
    addTearDown(bloc.close);
    return bloc;
  }

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<S> waitForState<S>(BlocBase<S> bloc, bool Function(S state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Write [column] of the resource [rowId] as a peer would have, stamped by it.
  Future<void> peerWrites(String rowId, String column, String value) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE budget_resources SET $column = ? WHERE id = ?', [
      value,
      rowId,
    ]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [
        'budget_resources',
        rowId,
        column,
        1000000 + DateTime.now().microsecondsSinceEpoch % 1000,
        'peer',
      ],
    );
  }

  /// Get the conflict rows the project holds.
  Future<List<OcptSyncConflictRow>> conflicts() async {
    final database = projectsManager.currentProject!.database;

    return database.select(database.ocptSyncConflictsTable).get();
  }

  /// Open a dialog on a resource, let a peer write [peerColumn], then confirm the dialog with
  /// [edited] fields over the resource it was opened on.
  Future<OcptBudgetResource> confirmDialog({
    required String peerColumn,
    required String peerValue,
    required OcptBudgetResourceFormFields Function(OcptBudgetResource opened) edited,
  }) async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final financingBloc = buildFinancing(bloc);
    await waitForState(bloc, (state) => !state.isLoading);
    final project = projectsManager.currentProject!;
    final resourceId = await projectsManager.budgetFinancingService
        .createResource(database: project.database, label: 'Original')
        .maybeValueOrFail;
    bloc.add(const OcptBudgetProjectSettingsChangedEvent());
    final opened = (await waitForState(
      bloc,
      (state) => state.resources.isNotEmpty,
    )).resources.single;
    // The dialog is open on `opened`; meanwhile a peer's write is applied.
    await peerWrites(resourceId!, peerColumn, peerValue);

    financingBloc.add(
      OcptBudgetResourceUpdateConfirmedEvent(
        resourceId: resourceId,
        fields: edited(opened),
        bases: ocptBudgetResourceBases(opened),
      ),
    );
    await pumpEventQueue();
    await financingBloc.flushPendingWrites();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final stored = await project.database
        .select(project.database.ocptBudgetResourcesTable)
        .getSingle();

    return OcptBudgetResource.fromRow(stored);
  }

  /// Build the fields of [opened] with [label] and [notes] replaced.
  OcptBudgetResourceFormFields fieldsOf(
    OcptBudgetResource opened, {
    String? label,
    String? notes,
  }) => OcptBudgetResourceFormFields(
    groupKind: opened.groupKind,
    personId: opened.personId,
    label: label ?? opened.label,
    amountCents: opened.amountCents,
    status: opened.status,
    isReimbursable: opened.isReimbursable,
    notes: notes ?? opened.notes,
    accountId: null,
  );

  test('a dialog that changes another column leaves the peer value and records nothing', () async {
    final stored = await confirmDialog(
      peerColumn: 'notes',
      peerValue: 'peer notes',
      edited: (opened) => fieldsOf(opened, label: 'Renamed'),
    );

    expect(stored.label, 'Renamed');
    expect(stored.notes, 'peer notes');
    expect(await conflicts(), isEmpty);
  });

  test('a dialog that changes the column a peer wrote keeps both values', () async {
    final stored = await confirmDialog(
      peerColumn: 'notes',
      peerValue: 'peer notes',
      edited: (opened) => fieldsOf(opened, notes: 'my notes'),
    );

    expect(stored.notes, 'my notes');
    final found = await conflicts();
    expect(found, hasLength(1));
    expect(found.single.loserText, contains('peer notes'));
  });

  test('a lone project raises nothing when a dialog is confirmed', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final financingBloc = buildFinancing(bloc);
    await waitForState(bloc, (state) => !state.isLoading);
    final project = projectsManager.currentProject!;
    final resourceId = await projectsManager.budgetFinancingService
        .createResource(database: project.database, label: 'Original')
        .maybeValueOrFail;
    bloc.add(const OcptBudgetProjectSettingsChangedEvent());
    final opened = (await waitForState(
      bloc,
      (state) => state.resources.isNotEmpty,
    )).resources.single;

    financingBloc.add(
      OcptBudgetResourceUpdateConfirmedEvent(
        resourceId: resourceId!,
        fields: fieldsOf(opened, notes: 'mine'),
        bases: ocptBudgetResourceBases(opened),
      ),
    );
    await waitForState(bloc, (state) => state.resources.single.notes == 'mine');

    expect(await conflicts(), isEmpty);
  });

  test('the bases of every dialog read like the rows they describe', () async {
    final database = projectsManager.currentProject!.database;
    final project = projectsManager.currentProject!;
    final resourceId = await projectsManager.budgetFinancingService
        .createResource(database: project.database, label: 'Original')
        .maybeValueOrFail;
    final row = await (database.select(
      database.ocptBudgetResourcesTable,
    )..where((table) => table.id.equals(resourceId!))).getSingle();
    final json = row.toJson();

    for (final entry in ocptBudgetResourceBases(OcptBudgetResource.fromRow(row)).entries) {
      expect(json[entry.key], entry.value, reason: entry.key);
    }
  });

  test('the confirmation tells a dialog whether the write answered ok', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final financingBloc = buildFinancing(bloc);
    await waitForState(bloc, (state) => !state.isLoading);
    final project = projectsManager.currentProject!;
    final resourceId = await projectsManager.budgetFinancingService
        .createResource(database: project.database, label: 'Original')
        .maybeValueOrFail;
    bloc.add(const OcptBudgetProjectSettingsChangedEvent());
    final opened = (await waitForState(
      bloc,
      (state) => state.resources.isNotEmpty,
    )).resources.single;
    OcptBudgetResourceUpdateConfirmedEvent confirmation(Completer<bool> saved) =>
        OcptBudgetResourceUpdateConfirmedEvent(
          resourceId: resourceId!,
          fields: fieldsOf(opened, label: 'Renamed'),
          bases: ocptBudgetResourceBases(opened),
          saved: saved,
        );

    await project.database.customStatement(
      'ALTER TABLE budget_resources RENAME TO budget_resources_gone',
    );
    final refused = Completer<bool>();
    financingBloc.add(confirmation(refused));
    expect(await refused.future.timeout(const Duration(seconds: 5)), isFalse);

    await project.database.customStatement(
      'ALTER TABLE budget_resources_gone RENAME TO budget_resources',
    );
    final accepted = Completer<bool>();
    financingBloc.add(confirmation(accepted));
    expect(await accepted.future.timeout(const Duration(seconds: 5)), isTrue);
  });
}
