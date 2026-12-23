// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_bloc_test_doubles.dart';

/// A shot list bloc that hears of the open project from the manager it was given, as the app's
/// own one does from the registered manager.
class _RenamedShotListBloc extends OcptShotListBloc {
  /// The manager whose open project the bloc hears of.
  final OcptProjectsManager manager;

  /// Get the stream of the open project of [manager].
  @override
  Stream<OcptOpenProjectModel?>? get currentProjectSource => manager.currentProjectStream;

  /// Class constructor
  _RenamedShotListBloc({required this.manager, required super.propertiesManager})
    : super(
        projectsManager: manager,
        routerManager: RecordingRouterManager(),
        exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
      );
}

/// Run the tests of the title a mode shows once the project is renamed.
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
    tempDir = await Directory.systemTemp.createTemp('ocpt_shot_list_renamed_test_');
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: testAppLanguageCode,
    );
    await projectsManager.initLifeCycle();
    final created = await projectsManager.createProject(
      name: 'My Movie',
      filePath: p.join(tempDir.path, 'movie.ocpt'),
    );
    expect(created.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<OcptShotListState> waitForState(
    OcptShotListBloc bloc,
    bool Function(OcptShotListState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test('shows the new name as its title once the project is renamed, losing nothing', () async {
    final bloc = _RenamedShotListBloc(
      manager: projectsManager,
      propertiesManager: propertiesManager,
    );
    final loaded = await waitForState(bloc, (state) => !state.isLoading && state.title.isNotEmpty);
    expect(loaded.title, 'My Movie');

    await projectsManager.renameCurrentProject('Les Vagues').okOrFail;
    final renamed = await waitForState(bloc, (state) => state.title == 'Les Vagues');

    expect(renamed.reloadEpoch, loaded.reloadEpoch, reason: 'no data is read again for a name');
    expect(renamed.snapshot, loaded.snapshot);
    expect(renamed.selectedSequenceId, loaded.selectedSequenceId);

    await bloc.close();
  });

  test('stops listening to the project once it is closed', () async {
    final bloc = _RenamedShotListBloc(
      manager: projectsManager,
      propertiesManager: propertiesManager,
    );
    await waitForState(bloc, (state) => !state.isLoading);

    await bloc.close();
    await projectsManager.renameCurrentProject('Les Vagues').okOrFail;

    expect(bloc.state.title, 'My Movie');
  });
}
