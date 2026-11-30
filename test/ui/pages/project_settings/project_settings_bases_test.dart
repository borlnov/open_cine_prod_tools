// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_event.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the settings that edit a row other devices write: the title and the number of
/// an episode, a mileage rate.
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;
  late String episodeId;
  late String rateId;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_project_settings_bases_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();
    await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    final database = projectsManager.currentProject!.database;
    episodeId = await projectsManager.screenplayService
        .createEpisode(database: database, title: "Two")
        .valueOrFail;
    rateId = await projectsManager.budgetFinancingService
        .createMileageRate(database: database, label: "Car")
        .valueOrFail;
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Write [column] of [table] row [rowId] as a peer would have, stamped by it.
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

  /// Get the journal entries the project holds.
  Future<List<OcptSyncConflictRow>> journal() async {
    final database = projectsManager.currentProject!.database;

    return (await database.select(database.ocptSyncConflictsTable).get())
        .where((row) => row.kind == OcptSyncConflictKind.fieldJournal)
        .toList();
  }

  /// Build a bloc and wait for its first load to end.
  Future<OcptProjectSettingsBloc> loadedBloc() async {
    final bloc = OcptProjectSettingsBloc(projectsManager: projectsManager);
    addTearDown(bloc.close);
    await bloc.stream.firstWhere((state) => !state.isLoading).timeout(const Duration(seconds: 5));

    return bloc;
  }

  /// Wait for [bloc] to emit a state matching [predicate].
  Future<OcptProjectSettingsState> waitFor(
    OcptProjectSettingsBloc bloc,
    bool Function(OcptProjectSettingsState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test('an episode title committed after a peer wrote one is told in the journal', () async {
    final bloc = await loadedBloc();
    await peerWrites('screenplays', episodeId, 'title', 'title', 'Peer title');

    bloc.add(
      OcptProjectSettingsEpisodeTitleChangedEvent(screenplayId: episodeId, title: 'My title'),
    );
    await waitFor(bloc, (state) => state.episodes.any((episode) => episode.title == 'My title'));

    final entries = await journal();
    expect(entries, hasLength(1));
    expect(entries.single.loserText, contains('Peer title'));
  });

  test('an episode number committed after a peer wrote one is told in the journal', () async {
    final bloc = await loadedBloc();
    await peerWrites('screenplays', episodeId, 'number', 'number', 7);

    bloc.add(OcptProjectSettingsEpisodeNumberChangedEvent(screenplayId: episodeId, number: 9));
    await waitFor(bloc, (state) => state.episodes.any((episode) => episode.number == 9));

    final entries = await journal();
    expect(entries, hasLength(1));
    expect(entries.single.columnName, 'number');
  });

  test('a mileage rate label committed after a peer wrote one is told in the journal', () async {
    final bloc = await loadedBloc();
    await peerWrites('budget_mileage_rates', rateId, 'label', 'label', 'Peer car');

    bloc.add(OcptProjectSettingsMileageRateLabelChangedEvent(rateId: rateId, label: 'My car'));
    await waitFor(bloc, (state) => state.mileageRates.any((rate) => rate.label == 'My car'));

    final entries = await journal();
    expect(entries, hasLength(1));
    expect(entries.single.loserText, contains('Peer car'));
  });

  test('a title nobody else wrote is written with nothing told', () async {
    final bloc = await loadedBloc();

    bloc.add(
      OcptProjectSettingsEpisodeTitleChangedEvent(screenplayId: episodeId, title: 'My title'),
    );
    await waitFor(bloc, (state) => state.episodes.any((episode) => episode.title == 'My title'));

    expect(await journal(), isEmpty);
  });
}
