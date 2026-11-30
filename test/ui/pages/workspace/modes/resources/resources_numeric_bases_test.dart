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
import 'package:open_cine_prod_tools/types/ocpt_element_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_location_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_person_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_locations_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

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
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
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

  test('a commute typed on while a peer wrote one is told in the journal', () async {
    final bloc = buildBloc();
    final people = OcptResourcesPeopleBloc(
      modeBloc: bloc,
      projectsManager: projectsManager,
      fieldEditDebounce: _neverDebounce,
    );
    await waitForState(bloc, (state) => !state.isLoading);
    people.add(const OcptResourcesPersonCreationRequestedEvent());
    final created = await waitForState(bloc, (state) => state.selectedPersonId != null);
    final personId = created.selectedPersonId!;

    people.add(
      OcptResourcesPersonFieldChangedEvent(
        personId: personId,
        field: OcptPersonField.commuteKmMilli,
        rawValue: '12',
      ),
    );
    await waitForState(people, (state) => state.pendingFieldEdits.isNotEmpty);
    await peerWrites('people', personId, 'commute_km_milli', 'commuteKmMilli', 5000);
    await bloc.reload({OcptResourcesReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect(bloc.state.selectedPerson!.commuteKmMilli, 12000);
    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.loserText, contains('5000'));
    await people.close();
    await bloc.close();
  });

  test('an element cost typed on while a peer wrote one is told in the journal', () async {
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

    elements.add(
      OcptResourcesElementFieldChangedEvent(
        elementId: elementId,
        field: OcptElementField.cost,
        rawValue: '12',
      ),
    );
    await waitForState(elements, (state) => state.pendingElementFieldEdits.isNotEmpty);
    await peerWrites('elements', elementId, 'cost', 'cost', 500);
    await bloc.reload({OcptResourcesReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect(bloc.state.selectedElement!.cost, 1200);
    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.loserText, contains('500'));
    await elements.close();
    await bloc.close();
  });

  test('a latitude typed on while a peer wrote one is told in the journal', () async {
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

    locations.add(
      OcptResourcesLocationFieldChangedEvent(
        locationId: locationId,
        field: OcptLocationField.latitude,
        rawValue: '48.5',
      ),
    );
    await waitForState(locations, (state) => state.pendingLocationFieldEdits.isNotEmpty);
    await peerWrites('locations', locationId, 'latitude', 'latitude', 45.25);
    await bloc.reload({OcptResourcesReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect(bloc.state.selectedLocation!.latitude, 48.5);
    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.loserText, contains('45.25'));
    await locations.close();
    await bloc.close();
  });

  test('a number left as it was is not written over one of a peer', () async {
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

    // The field showed nothing, and was left so.
    locations.add(
      OcptResourcesLocationFieldChangedEvent(
        locationId: locationId,
        field: OcptLocationField.latitude,
        rawValue: '',
      ),
    );
    await waitForState(locations, (state) => state.pendingLocationFieldEdits.isNotEmpty);
    await peerWrites('locations', locationId, 'latitude', 'latitude', 45.25);
    await bloc.reload({OcptResourcesReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect(bloc.state.selectedLocation!.latitude, 45.25);
    expect(await conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
    await locations.close();
    await bloc.close();
  });
}
