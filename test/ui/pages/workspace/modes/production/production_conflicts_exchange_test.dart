// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';

import '../../../../../managers/sync/services/ocpt_field_conflict_test_doubles.dart';
import '../../../../../managers/sync/services/ocpt_sync_replica_test_doubles.dart';
import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the production mode over what two replicas really exchanged.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final harness = ProductionHarness();
  late OcptSyncManager syncManager;
  late Directory relayDirectory;
  late OcptFolderRemoteStorage relay;
  late String taskId;

  setUpAll(() async {
    await harness.setUpAll();
    syncManager = OcptSyncManager(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
    );
    OcptGlobalManager.instance.managers.registerSingleton<OcptSyncManager>(syncManager);
  });
  setUp(() async {
    await harness.setUp();
    relayDirectory = await createRelayDirectory('ocpt_production_mode_');
    relay = OcptFolderRemoteStorage(Directory('${relayDirectory.path}/relay')..createSync());
    await harness.database
        .into(harness.database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: ocptSyncReplicaScreenplayId,
            title: 'Title',
            fountainText: const Value(''),
            updatedAt: DateTime.utc(2026),
          ),
        );
    taskId = await harness.seedTask("Book the van", DateTime(2026, 4, 10), DateTime(2026, 4, 20));
  });
  tearDown(() async {
    await harness.tearDown();
    await relayDirectory.delete(recursive: true);
  });

  /// Write [mine] on the open project and [theirs] on a copy of it, then exchange both.
  Future<void> diverge(
    WidgetTester tester,
    Map<String, Object?> mine,
    Map<String, Object?> theirs,
  ) async => tester.runAsync(() async {
    final a = OcptSyncReplica('device-a', harness.database);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${relayDirectory.path}/b.ocpt'));
    await b.sync(relay);
    await a.setColumns('tasks', taskId, mine);
    await b.setColumns('tasks', taskId, theirs);
    for (var round = 0; round < 4; round++) {
      await a.sync(relay);
      await b.sync(relay);
    }
    await b.close();
    await harness.database.customStatement(
      "INSERT INTO sync_pairings (project_id, relay_base_url) VALUES ('p', 'http://relay')",
    );
  });

  /// Put the real blocs above [mode], and the count of the mode bar under it.
  Widget provided(Widget mode) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (context) => OcptConflictsBloc(
          projectsManager: harness.projectsManager,
          syncManager: syncManager,
          propertiesManager: harness.propertiesManager,
        ),
      ),
      BlocProvider(
        create: (context) => OcptConsistencyBloc(
          projectsManager: harness.projectsManager,
          syncManager: syncManager,
          propertiesManager: harness.propertiesManager,
        ),
      ),
    ],
    child: Column(
      children: [
        Expanded(child: mode),
        OcptConflictsBuilder(
          builder: (context, state) =>
              Text("open in production: ${state.openCountOf(OcptWorkspaceMode.production)}"),
        ),
      ],
    ),
  );

  /// Let the debounced reads of the blocs run and finish.
  Future<void> settle(WidgetTester tester) async {
    for (var turn = 0; turn < 8; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
  }

  Future<Tr> mountOnTask(WidgetTester tester) async {
    final tr = await harness.mount(tester, around: provided);
    await settle(tester);
    tester
        .element(find.byType(OcptWorkspaceShell))
        .read<OcptProductionBloc>()
        .add(OcptProductionTaskSelectedEvent(taskId: taskId));
    await settle(tester);

    return tr;
  }

  Future<void> openTab(WidgetTester tester, OcptProductionRightDockTab tab) async {
    tester
        .element(find.byType(OcptWorkspaceShell))
        .read<OcptProductionBloc>()
        .add(OcptProductionRightDockTabSelectedEvent(tab: tab));
    await settle(tester);
  }

  testWidgets("a description written apart is a card, which resolved shows in the sheet", (
    tester,
  ) async {
    await diverge(tester, {'description': 'from here'}, {'description': 'from there'});
    final tr = await mountOnTask(tester);
    final kept = (await harness.readPlan()).tasks.single.description;
    final other = kept == 'from here' ? 'from there' : 'from here';

    expect(find.text("open in production: 1"), findsOneWidget);
    expect(find.widgetWithText(TextField, kept), findsOneWidget);

    await tester.ensureVisible(find.text(tr.conflictActionTakeOther).first);
    await tester.tap(find.text(tr.conflictActionTakeOther).first);
    await settle(tester);

    expect((await harness.readPlan()).tasks.single.description, other);
    expect(find.widgetWithText(TextField, other), findsOneWidget);
    expect(find.text("open in production: 0"), findsOneWidget);
    await harness.leave(tester);
  });

  testWidgets("a title still being typed is written before a decision, and kept", (tester) async {
    await diverge(tester, {'description': 'from here'}, {'description': 'from there'});
    final tr = await mountOnTask(tester);

    await tester.enterText(find.widgetWithText(TextField, "Book the van"), "Book two vans");
    await tester.pump();
    await tester.ensureVisible(find.text(tr.conflictActionTakeOther).first);
    await tester.tap(find.text(tr.conflictActionTakeOther).first);
    await settle(tester);

    expect((await harness.readPlan()).tasks.single.title, "Book two vans");
    expect(find.widgetWithText(TextField, "Book two vans"), findsOneWidget);
    await harness.leave(tester);
  });

  testWidgets("a delete that met an edit is a card in the sheet of the task brought back", (
    tester,
  ) async {
    await diverge(tester, {'title': 'Book the lorry'}, {'is_deleted': 1});
    final tr = await harness.mount(tester, around: provided);
    await settle(tester);
    await openTab(tester, OcptProductionRightDockTab.conflicts);

    expect(find.text("open in production: 1"), findsOneWidget);
    await tester.ensureVisible(find.text(tr.conflictActionRestore));
    await tester.tap(find.text(tr.conflictActionRestore));
    await settle(tester);

    expect((await harness.readPlan()).tasks.single.title, 'Book the lorry');
    expect(find.text('Book the lorry'), findsWidgets);
    await harness.leave(tester);
  });

  testWidgets("crossed dates are an alert, gone once the date is corrected", (tester) async {
    // A day as the project file stores it.
    String stored(DateTime day) => day.toIso8601String();
    await diverge(
      tester,
      {'start_date': stored(DateTime(2026, 4, 18))},
      {'deadline': stored(DateTime(2026, 4, 15))},
    );
    final tr = await mountOnTask(tester);
    await openTab(tester, OcptProductionRightDockTab.alerts);
    expect(find.text(tr.consistencySummary(1)), findsOneWidget);

    tester
        .element(find.byType(OcptWorkspaceShell))
        .read<OcptProductionInspectorBloc>()
        .add(
          OcptProductionTaskDeadlineChangedEvent(taskId: taskId, deadline: DateTime(2026, 4, 30)),
        );
    // The sheet of the task, which the correction is made in, is another tab than the alerts.
    await settle(tester);

    expect(find.text(tr.consistencyEmpty), findsOneWidget);
    await harness.leave(tester);
  });

  testWidgets("a preview shows a card with nothing to decide it with", (tester) async {
    await diverge(tester, {'description': 'from here'}, {'description': 'from there'});
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    final tr = await harness.mount(tester, around: provided);
    await settle(tester);
    await openTab(tester, OcptProductionRightDockTab.conflicts);

    expect(find.text(tr.conflictActionTakeOther), findsNothing);
    await harness.leave(tester);
  });
}
