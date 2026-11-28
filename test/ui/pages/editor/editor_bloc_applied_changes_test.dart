// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_reload_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_event.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';
import 'editor_bloc_test_doubles.dart';

/// An editor bloc whose changes another replica applied come from the test.
class _SyncedEditorBloc extends OcptEditorBloc {
  /// What the test announces as applied by the sync.
  final StreamController<OcptAppliedChanges> applied;

  /// Get the stream the test feeds.
  @override
  Stream<OcptAppliedChanges>? get appliedChangesSource => applied.stream;

  /// Class constructor
  _SyncedEditorBloc({
    required super.projectsManager,
    required super.propertiesManager,
    required this.applied,
  }) : super(
         routerManager: RecordingRouterManager(),
         exportManager: InertExportManager(),
         parseDebounce: const Duration(milliseconds: 20),
         autosaveDebounce: const Duration(hours: 1),
       );
}

/// Run the tests of what the editor bloc does with the text another replica's changes bring.
void main() {
  const loaded = 'INT. HOUSE - DAY\n\nLine one.\n\nLine two.\n\nLine three.';

  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;
  late StreamController<OcptAppliedChanges> applied;
  late _SyncedEditorBloc bloc;

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<OcptEditorState> waitForState(bool Function(OcptEditorState state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_editor_applied_changes_test_');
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

    final project = projectsManager.currentProject!;
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: loaded,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;

    applied = StreamController<OcptAppliedChanges>.broadcast();
    bloc = _SyncedEditorBloc(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
      applied: applied,
    );
    await waitForState((state) => !state.isLoading);
  });

  tearDown(() async {
    await bloc.close();
    await applied.close();
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Write [text] into the project as the sync of another replica would, and announce it.
  Future<void> storeAndAnnounce(String text) async {
    final project = projectsManager.currentProject!;
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: text,
          snapshotReason: OcptSnapshotReason.merge,
        )
        .okOrFail;
    applied.add(
      OcptAppliedChanges(
        tableNames: const {'screenplays'},
        screenplayIds: {project.primaryScreenplayId},
      ),
    );
  }

  test('a clean buffer takes the text another replica brought, silently', () async {
    final epoch = bloc.state.reloadEpoch;

    await storeAndAnnounce(loaded.replaceFirst('Line one.', 'Line one, from elsewhere.'));
    final state = await waitForState((state) => state.text.contains('from elsewhere'));

    expect(state.isDirty, isFalse);
    expect(state.baseText, state.text);
    expect(state.reloadEpoch, greaterThan(epoch));
    expect(state.hasSaveError, isFalse);
    expect(state.reloadCause, OcptEditorReloadCause.storedText);
  });

  test('changes that touch another screenplay leave the buffer alone', () async {
    final project = projectsManager.currentProject!;
    await storeAndAnnounce(loaded.replaceFirst('Line one.', 'Line one, from elsewhere.'));
    await waitForState((state) => state.text.contains('from elsewhere'));
    final text = bloc.state.text;

    applied.add(const OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {'another'}));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(bloc.state.text, text);
    expect(project.primaryScreenplayId, isNot('another'));
  });

  test(
    'a buffer with typing in it is not replaced, and its save merges the stored text in',
    () async {
      bloc.add(
        OcptEditorTextChangedEvent(text: loaded.replaceFirst('Line three.', 'Line three, typed.')),
      );
      await waitForState((state) => state.isDirty);

      await storeAndAnnounce(loaded.replaceFirst('Line one.', 'Line one, from elsewhere.'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.text, contains('Line three, typed.'));
      expect(bloc.state.text, isNot(contains('from elsewhere')));

      bloc.add(const OcptEditorSaveRequestedEvent(isManual: true));
      final merged = await waitForState(
        (state) => !state.isDirty && !state.isSaving && state.text.contains('from elsewhere'),
      );

      expect(merged.text, contains('Line three, typed.'));
      expect(merged.baseText, merged.text);
      final project = projectsManager.currentProject!;
      final stored = await projectsManager.screenplayService
          .loadScreenplayText(database: project.database, screenplayId: project.primaryScreenplayId)
          .valueOrFail;
      expect(stored, merged.text);
    },
  );

  test(
    'a dirty buffer flushed when the bloc is disposed merges the stored text, not overwrites it',
    () async {
      bloc.add(
        OcptEditorTextChangedEvent(text: loaded.replaceFirst('Line three.', 'Line three, typed.')),
      );
      await waitForState((state) => state.isDirty);
      // Another replica's text lands in the project while the buffer is still dirty.
      await storeAndAnnounce(loaded.replaceFirst('Line one.', 'Line one, from elsewhere.'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await bloc.disposeLifeCycle();

      final project = projectsManager.currentProject!;
      final stored = await projectsManager.screenplayService
          .loadScreenplayText(database: project.database, screenplayId: project.primaryScreenplayId)
          .valueOrFail;
      expect(stored, contains('Line one, from elsewhere.'));
      expect(stored, contains('Line three, typed.'));
    },
  );
}
