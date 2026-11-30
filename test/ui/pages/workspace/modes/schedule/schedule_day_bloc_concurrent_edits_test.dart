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
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_day_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_day_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// A router manager whose [pop] only records that it was called: these bloc tests don't build a
/// real GoRouter for it to operate on.
class _RecordingRouterManager extends OcptRouterManager {
  /// Completes when [pop] is called, so a test can wait for it.
  final _popCompleter = Completer<void>();

  /// Completes the moment [pop] is called.
  Future<void> get onPop => _popCompleter.future;

  /// Records the call instead of delegating to the (never initialized) GoRouter.
  @override
  void pop<Y extends Object?>([Y? result]) {
    if (!_popCompleter.isCompleted) {
      _popCompleter.complete();
    }
  }
}

/// How long a day bloc waits before it writes what was typed, for the tests that wait for it.
const _shortDebounce = Duration(milliseconds: 60);

/// A debounce no test waits out, for the tests that must find an edit still pending.
const _neverDebounce = Duration(days: 1);

/// Run the tests of the schedule's edits meeting another replica's write.
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;

  setUpAll(() async {
    // Creating the global manager makes appLogger() resolvable; the bloc's dependencies
    // themselves are passed to it explicitly below.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_schedule_day_bloc_test_");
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

  /// Writes [text] as the project's screenplay, which reconciles its scene index and therefore
  /// gives the schedule mode's shot list a scene to hang a shot off.
  Future<void> writeScreenplay(String text) async {
    final project = projectsManager.currentProject!;

    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: text,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
  }

  /// Writes a one-scene screenplay, creates a shot in it, a shooting day with its default slot,
  /// and places the shot on that slot.
  Future<({String shotId, String dayId, String slotId, String blockId})> writePlacedShot() async {
    await writeScreenplay("INT. HOUSE - DAY\n\nAction one.\n");
    final project = projectsManager.currentProject!;
    final sceneId = (await (project.database.select(
      project.database.ocptScenesTable,
    )).get()).single.id;

    final shotId = await projectsManager.shotListService
        .createShot(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          sceneId: sceneId,
        )
        .maybeValueOrFail;
    expect(shotId, isNotNull);

    final dayId = await projectsManager.scheduleService
        .createDay(database: project.database, date: DateTime(2026, 8, 10))
        .maybeValueOrFail;
    expect(dayId, isNotNull);

    final snapshot = await projectsManager.scheduleService
        .loadSchedule(database: project.database)
        .valueOrFail;
    final slotId = snapshot.slotsByDayId[dayId]!.single.id;

    final blockId = await projectsManager.scheduleService
        .placeShot(database: project.database, slotId: slotId, shotId: shotId!)
        .maybeValueOrFail;
    expect(blockId, isNotNull);

    return (shotId: shotId, dayId: dayId!, slotId: slotId, blockId: blockId!);
  }

  /// Reads the schedule straight from the database.
  Future<OcptScheduleSnapshot> readSchedule() => projectsManager.scheduleService
      .loadSchedule(database: projectsManager.currentProject!.database)
      .valueOrFail;

  /// Builds the mode bloc wired to the test project.
  OcptScheduleBloc buildBloc() => OcptScheduleBloc(
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: _RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
  );

  /// Builds the day bloc of [modeBloc], writing what is typed after [fieldEditDebounce].
  OcptScheduleDayBloc buildDay(
    OcptScheduleBloc modeBloc, {
    Duration fieldEditDebounce = _shortDebounce,
  }) => OcptScheduleDayBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    fieldEditDebounce: fieldEditDebounce,
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<OcptScheduleState> waitForState(
    OcptScheduleBloc bloc,
    bool Function(OcptScheduleState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<OcptScheduleDayState> waitForDayState(
    OcptScheduleDayBloc bloc,
    bool Function(OcptScheduleDayState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Write [column] of [table] row [rowId] as a peer would have, stamped by it.
  Future<void> peerWrites(
    String table,
    String rowId,
    String column,
    String dartColumn,
    String value,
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

  /// Type [field] of [targetId] while a peer writes [column] of [table] before the flush.
  Future<void> typeWhilePeerWrites({
    required OcptScheduleField field,
    required String Function(({String shotId, String dayId, String slotId, String blockId}))
    targetOf,
    required String table,
    required String column,
    required String dartColumn,
    required String? peerValue,
    required void Function(List<OcptSyncConflictRow> long, List<OcptSyncConflictRow> journal) check,
  }) async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final targetId = targetOf(fixture);

    dayBloc.add(OcptScheduleFieldChangedEvent(targetId: targetId, field: field, rawValue: 'typed'));
    await waitForDayState(dayBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    if (peerValue != null) {
      await peerWrites(table, targetId, column, dartColumn, peerValue);
      await bloc.reload({OcptScheduleReloadScope.schedule});
    }
    dayBloc.add(
      OcptScheduleFieldChangedEvent(targetId: targetId, field: field, rawValue: 'typed more'),
    );
    await waitForDayState(
      dayBloc,
      (state) => state.pendingFieldEdits.values.contains('typed more'),
    );

    expect(await bloc.flushAllPendingWrites(), isTrue);

    check(
      await conflictsOf(OcptSyncConflictKind.fieldOverwritten),
      await conflictsOf(OcptSyncConflictKind.fieldJournal),
    );
    await dayBloc.close();
    await bloc.close();
  }

  test('a long text typed on while a peer wrote it keeps both texts', () async {
    await typeWhilePeerWrites(
      field: OcptScheduleField.dayNotes,
      targetOf: (fixture) => fixture.dayId,
      table: 'shooting_days',
      column: 'notes',
      dartColumn: 'notes',
      peerValue: 'the peer notes',
      check: (long, journal) {
        expect(long, hasLength(1));
        expect(long.single.loserText, contains('the peer notes'));
        expect(journal, isEmpty);
      },
    );
  });

  test('a short value typed on while a peer wrote it is told in the journal', () async {
    await typeWhilePeerWrites(
      field: OcptScheduleField.slotLabel,
      targetOf: (fixture) => fixture.slotId,
      table: 'shooting_slots',
      column: 'label',
      dartColumn: 'label',
      peerValue: 'Cave',
      check: (long, journal) {
        expect(journal, hasLength(1));
        expect(journal.single.loserText, contains('Cave'));
        expect(long, isEmpty);
      },
    );
  });

  test('a project nobody else writes to never raises anything', () async {
    await typeWhilePeerWrites(
      field: OcptScheduleField.dayNotes,
      targetOf: (fixture) => fixture.dayId,
      table: 'shooting_days',
      column: 'notes',
      dartColumn: 'notes',
      peerValue: null,
      check: (long, journal) {
        expect(long, isEmpty);
        expect(journal, isEmpty);
      },
    );
  });

  test('fifty peer writes while typing leave one conflict and every keystroke', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);

    var typed = '';
    for (var i = 0; i < 50; i++) {
      typed += 'k';
      dayBloc.add(
        OcptScheduleFieldChangedEvent(
          targetId: fixture.dayId,
          field: OcptScheduleField.dayNotes,
          rawValue: typed,
        ),
      );
      await peerWrites('shooting_days', fixture.dayId, 'notes', 'notes', 'peer $i');
      await bloc.reload({OcptScheduleReloadScope.schedule});
    }
    await waitForDayState(dayBloc, (state) => state.pendingFieldEdits.values.contains(typed));

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer 49'));
    expect((await readSchedule()).daysById[fixture.dayId]!.notes, typed);
    await dayBloc.close();
    await bloc.close();
  });

  test('a flush that fails keeps the typed text pending', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    dayBloc.add(
      OcptScheduleFieldChangedEvent(
        targetId: fixture.dayId,
        field: OcptScheduleField.dayNotes,
        rawValue: 'typed',
      ),
    );
    await waitForDayState(dayBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE shooting_days RENAME TO shooting_days_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);
    expect(dayBloc.state.pendingFieldEdits.values, contains('typed'));

    await database.customStatement('ALTER TABLE shooting_days_gone RENAME TO shooting_days');
    await dayBloc.close();
    await bloc.close();
  });

  test('a flush that failed half way does not write the keys before the failure again', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    dayBloc
      ..add(
        OcptScheduleFieldChangedEvent(
          targetId: fixture.dayId,
          field: OcptScheduleField.dayNotes,
          rawValue: 'typed day notes',
        ),
      )
      ..add(
        OcptScheduleFieldChangedEvent(
          targetId: fixture.blockId,
          field: OcptScheduleField.blockNotes,
          rawValue: 'typed block notes',
        ),
      );
    await waitForDayState(dayBloc, (state) => state.pendingFieldEdits.length == 2);
    final database = projectsManager.currentProject!.database;
    await database.customStatement(
      "CREATE TRIGGER refuse_blocks BEFORE UPDATE ON shooting_day_blocks "
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );

    expect(await bloc.flushAllPendingWrites(), isFalse);

    // The day notes landed; a peer then wrote them, and the refusal is lifted.
    await peerWrites('shooting_days', fixture.dayId, 'notes', 'notes', 'the peer day notes');
    await database.customStatement('DROP TRIGGER refuse_blocks');
    expect(await bloc.flushAllPendingWrites(), isTrue);

    final snapshot = await readSchedule();
    final day = snapshot.days.firstWhere((day) => day.id == fixture.dayId);
    expect(day.notes, 'the peer day notes', reason: 'the day notes were written once, not again');
    await dayBloc.close();
    await bloc.close();
  });

  test('a duration set after a peer set one is told in the journal', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc);
    await waitForState(bloc, (state) => !state.isLoading);

    // A peer's duration is in the project, which the mode has not read yet.
    await peerWrites(
      'shooting_day_blocks',
      fixture.blockId,
      'duration_minutes',
      'durationMinutes',
      '45',
    );

    dayBloc.add(
      OcptScheduleBlockDurationChangedEvent(blockId: fixture.blockId, durationMinutes: 60),
    );
    await waitForState(
      bloc,
      (state) => state.snapshot!.blocksByDayId[fixture.dayId]!.single.durationMinutes == 60,
    );

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'durationMinutes');
    expect(journal.single.loserText, contains('45'));
    await dayBloc.close();
    await bloc.close();
  });

  test('a status set after a peer set one is told in the journal', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);

    await peerWrites('shooting_days', fixture.dayId, 'status', 'status', 'cancelled');

    bloc.add(
      OcptScheduleDayStatusChangedEvent(dayId: fixture.dayId, status: OcptShootingDayStatus.shot),
    );
    await waitForState(
      bloc,
      (state) => state.daysById[fixture.dayId]?.status == OcptShootingDayStatus.shot,
    );

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'status');
    expect(journal.single.loserText, contains('cancelled'));
    await bloc.close();
  });

  test('a change nobody else made over is written with nothing told', () async {
    final fixture = await writePlacedShot();
    final bloc = buildBloc();
    final dayBloc = buildDay(bloc);
    await waitForState(bloc, (state) => !state.isLoading);

    dayBloc.add(
      OcptScheduleBlockDurationChangedEvent(blockId: fixture.blockId, durationMinutes: 60),
    );
    await waitForState(
      bloc,
      (state) => state.snapshot!.blocksByDayId[fixture.dayId]!.single.durationMinutes == 60,
    );

    expect(await conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
    await dayBloc.close();
    await bloc.close();
  });
}
