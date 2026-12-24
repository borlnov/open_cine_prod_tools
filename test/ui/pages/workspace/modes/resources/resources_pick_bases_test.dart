// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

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
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_locations_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_roles_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// A router manager whose [pop] does nothing: these bloc tests don't build a real GoRouter for it
/// to operate on.
class _RecordingRouterManager extends OcptRouterManager {
  /// Ignore the pop: this double navigates nowhere.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// A debounce no test waits out, for the tests that must find an edit still pending.
const _neverDebounce = Duration(days: 1);

/// Run the tests of the numbers typed as text in the resources, written against another replica's.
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
    tempDir = await Directory.systemTemp.createTemp("ocpt_resources_numeric_bases_test_");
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

  OcptResourcesBloc buildBloc() => OcptResourcesBloc(
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: _RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: FileSelectorManager()),
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<S> waitForState<S>(BlocBase<S> bloc, bool Function(S state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Write [column] of the row [rowId] of [table] as a peer would have, stamped by it.
  Future<void> peerWrites(
    String table,
    String rowId,
    String column,
    String dartColumn,
    Object value,
  ) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE $table SET $column = ? WHERE id = ?', [value, rowId]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [table, rowId, dartColumn, 1000000 + DateTime.now().microsecondsSinceEpoch % 100000, 'peer'],
    );
  }

  /// Get the conflict rows of [kind] the project holds.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async {
    final database = projectsManager.currentProject!.database;

    return (await database.select(database.ocptSyncConflictsTable).get())
        .where((row) => row.kind == kind)
        .toList();
  }

  test('an element category picked after a peer picked one is told in the journal', () async {
    final bloc = buildBloc();
    final elements = OcptResourcesElementsBloc(
      modeBloc: bloc,
      projectsManager: projectsManager,
      fieldEditDebounce: _neverDebounce,
    );
    await waitForState(bloc, (state) => !state.isLoading);
    elements.add(
      const OcptResourcesElementCreationRequestedEvent(category: OcptElementCategory.prop),
    );
    final created = await waitForState(bloc, (state) => state.selectedElementId != null);
    final elementId = created.selectedElementId!;

    // A peer's pick is in the project, which the mode has not read yet.
    await peerWrites('elements', elementId, 'category', 'category', 'costume');
    elements.add(
      OcptResourcesElementCategoryChangedEvent(
        elementId: elementId,
        category: OcptElementCategory.vehicle,
      ),
    );
    await waitForState(
      bloc,
      (state) => state.selectedElement?.category == OcptElementCategory.vehicle,
    );

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'category');
    expect(journal.single.loserText, contains('costume'));
    await elements.close();
    await bloc.close();
  });

  test('a return day picked from a stale hour records the hour a peer set meanwhile', () async {
    final bloc = buildBloc();
    final elements = OcptResourcesElementsBloc(
      modeBloc: bloc,
      projectsManager: projectsManager,
      fieldEditDebounce: _neverDebounce,
    );
    await waitForState(bloc, (state) => !state.isLoading);
    elements.add(
      const OcptResourcesElementCreationRequestedEvent(category: OcptElementCategory.prop),
    );
    final created = await waitForState(bloc, (state) => state.selectedElementId != null);
    final elementId = created.selectedElementId!;
    final day = DateTime(2026, 3, 12);
    elements.add(
      OcptResourcesElementReturnChangedEvent(
        elementId: elementId,
        date: day,
        minute: 18 * 60,
        bases: const {},
      ),
    );
    await waitForState(bloc, (state) => state.selectedElement?.returnMinute != null);

    // The peer's hour arrives, and the mode reads it, while the picker is still open.
    await peerWrites('elements', elementId, 'return_minute', 'returnMinute', 20 * 60);
    await bloc.reload({OcptResourcesReloadScope.snapshot});
    elements.add(
      OcptResourcesElementReturnChangedEvent(
        elementId: elementId,
        date: DateTime(2026, 3, 14),
        minute: 18 * 60,
        bases: {'returnDate': day.millisecondsSinceEpoch, 'returnMinute': 18 * 60},
      ),
    );
    await waitForState(bloc, (state) => state.selectedElement?.returnDate == DateTime(2026, 3, 14));

    final conflicts =
        await conflictsOf(OcptSyncConflictKind.fieldOverwritten) +
        await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(conflicts, hasLength(1));
    expect(conflicts.single.columnName, 'returnMinute');
    expect(conflicts.single.loserText, contains('1200'));
    await elements.close();
    await bloc.close();
  });

  test('a permit status picked after a peer picked one is told in the journal', () async {
    final bloc = buildBloc();
    final locations = OcptResourcesLocationsBloc(
      modeBloc: bloc,
      projectsManager: projectsManager,
      fieldEditDebounce: _neverDebounce,
    );
    await waitForState(bloc, (state) => !state.isLoading);
    locations.add(const OcptResourcesLocationCreationRequestedEvent());
    final created = await waitForState(bloc, (state) => state.selectedLocationId != null);
    final locationId = created.selectedLocationId!;

    await peerWrites('locations', locationId, 'permit_status', 'permitStatus', 'requested');
    locations.add(
      OcptResourcesLocationPermitStatusChangedEvent(
        locationId: locationId,
        status: OcptPermitStatus.granted,
      ),
    );
    await waitForState(
      bloc,
      (state) => state.selectedLocation?.permitStatus == OcptPermitStatus.granted,
    );

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.loserText, contains('requested'));
    await locations.close();
    await bloc.close();
  });

  test('a role cast after a peer cast another person is told in the journal', () async {
    final database = projectsManager.currentProject!.database;
    final mine = await projectsManager.peopleService.createPerson(database: database).valueOrFail;
    final theirs = await projectsManager.peopleService.createPerson(database: database).valueOrFail;
    final bloc = buildBloc();
    final roles = OcptResourcesRolesBloc(
      modeBloc: bloc,
      projectsManager: projectsManager,
      fieldEditDebounce: _neverDebounce,
    );
    await waitForState(bloc, (state) => !state.isLoading);
    roles.add(const OcptResourcesRoleCreationRequestedEvent(kind: OcptRoleKind.speaking));
    final created = await waitForState(bloc, (state) => state.selectedRoleId != null);
    final roleId = created.selectedRoleId!;

    await peerWrites('roles', roleId, 'person_id', 'personId', theirs);
    roles.add(OcptResourcesRoleCastChangedEvent(roleId: roleId, personId: mine));
    await waitForState(bloc, (state) => state.selectedRole?.personId == mine);

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'personId');
    expect(journal.single.loserText, contains(theirs));
    await roles.close();
    await bloc.close();
  });
}
