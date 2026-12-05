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
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_bloc_test_doubles.dart';

/// A shot list bloc whose changes another replica applied come from the test.
class _SyncedShotListBloc extends OcptShotListBloc {
  /// What the test announces as applied by the sync.
  final StreamController<OcptAppliedChanges> applied;

  /// Get the stream the test feeds.
  @override
  Stream<OcptAppliedChanges>? get appliedChangesSource => applied.stream;

  /// Class constructor
  _SyncedShotListBloc({
    required super.projectsManager,
    required super.propertiesManager,
    required this.applied,
  }) : super(
         routerManager: RecordingRouterManager(),
         exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
       );
}

/// Run the tests of what a mode bloc does when another replica's changes were applied.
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
    tempDir = await Directory.systemTemp.createTemp('ocpt_shot_list_applied_changes_test_');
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

  test('reads its data again once changes another replica sent were applied', () async {
    final applied = StreamController<OcptAppliedChanges>.broadcast();
    final bloc = _SyncedShotListBloc(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
      applied: applied,
    );
    final loaded = await waitForState(bloc, (state) => !state.isLoading);
    final project = projectsManager.currentProject!;

    // The text, and so the sequences, come from the sync of another replica.
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: 'INT. HOUSE - DAY\n\nAction one.\n',
          snapshotReason: OcptSnapshotReason.merge,
        )
        .okOrFail;
    expect(loaded.sequences, isEmpty);

    applied.add(
      OcptAppliedChanges(
        tableNames: const {'scenes'},
        screenplayIds: {project.primaryScreenplayId},
      ),
    );
    final reloaded = await waitForState(bloc, (state) => state.sequences.isNotEmpty);

    expect(reloaded.reloadEpoch, greaterThan(loaded.reloadEpoch));
    await bloc.close();
    await applied.close();
  });

  test('stops listening once it is closed', () async {
    final applied = StreamController<OcptAppliedChanges>.broadcast();
    final bloc = _SyncedShotListBloc(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
      applied: applied,
    );
    await waitForState(bloc, (state) => !state.isLoading);

    await bloc.close();

    expect(applied.hasListener, isFalse);
    await applied.close();
  });
}
