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
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_person_unavailability.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_person_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_bloc.dart';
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

/// How long a people bloc waits before it writes what was typed, for the tests that wait for it.
const _shortDebounce = Duration(milliseconds: 30);

/// A debounce no test waits out, for the tests that must find an edit still pending.
const _neverDebounce = Duration(days: 1);

/// Run the tests of [OcptResourcesPeopleBloc].
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;

  setUpAll(() async {
    // Creating the global manager makes appLogger() (used by the bloc's write error path)
    // resolvable; the bloc's dependencies themselves are passed to it explicitly below.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_resources_people_bloc_test_");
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

  /// Builds the mode bloc wired to the test project.
  OcptResourcesBloc buildBloc() => OcptResourcesBloc(
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: _RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: FileSelectorManager()),
  );

  /// Builds the people bloc of [modeBloc], writing what is typed after [fieldEditDebounce].
  OcptResourcesPeopleBloc buildPeople(
    OcptResourcesBloc modeBloc, {
    Duration fieldEditDebounce = _shortDebounce,
    FileSelectorManager? fileSelectorManager,
  }) => OcptResourcesPeopleBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    fileSelectorManager: fileSelectorManager,
    fieldEditDebounce: fieldEditDebounce,
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<S> waitForState<S>(BlocBase<S> bloc, bool Function(S state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Creates a person through [peopleBloc] and waits for the mode to select them.
  Future<String> createPerson(
    OcptResourcesBloc modeBloc,
    OcptResourcesPeopleBloc peopleBloc,
  ) async {
    final before = modeBloc.state.peopleCount;
    final previouslySelected = modeBloc.state.selectedPersonId;
    peopleBloc.add(const OcptResourcesPersonCreationRequestedEvent());
    final state = await waitForState(
      modeBloc,
      (state) =>
          state.peopleCount == before + 1 &&
          state.selectedPersonId != null &&
          state.selectedPersonId != previouslySelected,
    );

    return state.selectedPersonId!;
  }

  /// Reads the address book straight from the database.
  Future<List<OcptPerson>> readPeople() => projectsManager.peopleService
      .loadPeople(
        database: projectsManager.currentProject!.database,
        projectFilePath: '/projects/test.ocpt',
      )
      .valueOrFail;

  /// Closes the blocs of a test, the view before its mode.
  Future<void> closeAll(OcptResourcesPeopleBloc peopleBloc, OcptResourcesBloc modeBloc) async {
    await peopleBloc.close();
    await modeBloc.close();
  }

  /// Write [column] of the person [personId] as a peer would have, stamped by it.
  Future<void> peerWrites(String personId, String column, String dartColumn, String value) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE people SET $column = ? WHERE id = ?', [value, personId]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [
        'people',
        personId,
        dartColumn,
        1000000 + DateTime.now().microsecondsSinceEpoch % 100000,
        'peer',
      ],
    );
  }

  /// Get the conflict rows of [kind] the project holds.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async {
    final database = projectsManager.currentProject!.database;

    return (await database.select(database.ocptSyncConflictsTable).get())
        .where((row) => row.kind == kind)
        .toList();
  }

  /// Type [field] on a person while a peer writes [column] before the typed text is flushed.
  Future<void> typeWhilePeerWrites({
    required OcptPersonField field,
    required String column,
    required String? peerValue,
    required void Function(List<OcptSyncConflictRow> long, List<OcptSyncConflictRow> journal) check,
  }) async {
    final bloc = buildBloc();
    final peopleBloc = buildPeople(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final personId = await createPerson(bloc, peopleBloc);

    peopleBloc.add(
      OcptResourcesPersonFieldChangedEvent(personId: personId, field: field, rawValue: 'typed'),
    );
    await waitForState(peopleBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    if (peerValue != null) {
      await peerWrites(personId, column, field.name, peerValue);
      await bloc.reload({OcptResourcesReloadScope.snapshot});
    }
    peopleBloc.add(
      OcptResourcesPersonFieldChangedEvent(
        personId: personId,
        field: field,
        rawValue: 'typed more',
      ),
    );
    await waitForState(
      peopleBloc,
      (state) => state.pendingFieldEdits.values.contains('typed more'),
    );

    expect(await bloc.flushAllPendingWrites(), isTrue);

    check(
      await conflictsOf(OcptSyncConflictKind.fieldOverwritten),
      await conflictsOf(OcptSyncConflictKind.fieldJournal),
    );
    await closeAll(peopleBloc, bloc);
  }

  test('a long text typed on while a peer wrote it keeps both texts', () async {
    await typeWhilePeerWrites(
      field: OcptPersonField.notes,
      column: 'notes',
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
      field: OcptPersonField.city,
      column: 'city',
      peerValue: 'Lyon',
      check: (long, journal) {
        expect(journal, hasLength(1));
        expect(journal.single.loserText, contains('Lyon'));
        expect(long, isEmpty);
      },
    );
  });

  test('a project nobody else writes to never raises anything', () async {
    await typeWhilePeerWrites(
      field: OcptPersonField.notes,
      column: 'notes',
      peerValue: null,
      check: (long, journal) {
        expect(long, isEmpty);
        expect(journal, isEmpty);
      },
    );
  });

  test('fifty peer writes while typing leave one conflict and every keystroke', () async {
    final bloc = buildBloc();
    final peopleBloc = buildPeople(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final personId = await createPerson(bloc, peopleBloc);

    var typed = '';
    for (var i = 0; i < 50; i++) {
      typed += 'k';
      peopleBloc.add(
        OcptResourcesPersonFieldChangedEvent(
          personId: personId,
          field: OcptPersonField.notes,
          rawValue: typed,
        ),
      );
      await peerWrites(personId, 'notes', 'notes', 'peer $i');
      await bloc.reload({OcptResourcesReloadScope.snapshot});
    }
    await waitForState(peopleBloc, (state) => state.pendingFieldEdits.values.contains(typed));

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer 49'));
    expect((await readPeople()).single.notes, typed);
    await closeAll(peopleBloc, bloc);
  });

  test('a flush that fails keeps the typed text pending', () async {
    final bloc = buildBloc();
    final peopleBloc = buildPeople(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final personId = await createPerson(bloc, peopleBloc);
    peopleBloc.add(
      OcptResourcesPersonFieldChangedEvent(
        personId: personId,
        field: OcptPersonField.notes,
        rawValue: 'typed',
      ),
    );
    await waitForState(peopleBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE people RENAME TO people_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);
    expect(peopleBloc.state.pendingFieldEdits.values, contains('typed'));

    await database.customStatement('ALTER TABLE people_gone RENAME TO people');
    await closeAll(peopleBloc, bloc);
  });

  test('a flush that failed half way does not write the keys before the failure again', () async {
    final bloc = buildBloc();
    final peopleBloc = buildPeople(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final first = await createPerson(bloc, peopleBloc);
    final second = await createPerson(bloc, peopleBloc);
    for (final id in [first, second]) {
      peopleBloc.add(
        OcptResourcesPersonFieldChangedEvent(
          personId: id,
          field: OcptPersonField.notes,
          rawValue: 'typed on $id',
        ),
      );
    }
    await waitForState(peopleBloc, (state) => state.pendingFieldEdits.length == 2);
    final database = projectsManager.currentProject!.database;
    await database.customStatement(
      "CREATE TRIGGER refuse_second BEFORE UPDATE ON people WHEN NEW.id = '$second' "
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );

    expect(await bloc.flushAllPendingWrites(), isFalse);

    // The first person's notes landed; a peer then wrote them, and the refusal is lifted.
    await peerWrites(first, 'notes', 'notes', 'the peer notes');
    await database.customStatement('DROP TRIGGER refuse_second');
    expect(await bloc.flushAllPendingWrites(), isTrue);

    final people = {for (final person in await readPeople()) person.id: person};
    expect(people[first]!.notes, 'the peer notes', reason: 'written once, not again');
    expect(people[second]!.notes, 'typed on $second');
    await closeAll(peopleBloc, bloc);
  });

  /// Open an unavailability row on a new person, let a peer write [peerColumn] of it, then save
  /// the row as its card does after its person changed [slot] and [reason] only.
  Future<OcptPersonUnavailability> saveRowAfterPeer({
    required String peerColumn,
    required String peerValue,
    required String dartPeerColumn,
    required OcptDayPartSlot slot,
    required String reason,
  }) async {
    final bloc = buildBloc();
    final peopleBloc = buildPeople(bloc, fieldEditDebounce: _neverDebounce);
    await waitForState(bloc, (state) => !state.isLoading);
    final personId = await createPerson(bloc, peopleBloc);
    final database = projectsManager.currentProject!.database;
    final rowId = await projectsManager.peopleService
        .addUnavailability(
          database: database,
          personId: personId,
          startDate: DateTime(2026, 8, 10),
          endDate: DateTime(2026, 8, 10),
          slot: OcptDayPartSlot.fullDay,
          reason: 'seed',
        )
        .valueOrFail;
    await bloc.reload({OcptResourcesReloadScope.snapshot});
    final opened = bloc.state.selectedPerson!.unavailabilities.single;
    await database.customStatement(
      'UPDATE person_unavailabilities SET $peerColumn = ? WHERE id = ?',
      [peerValue, rowId],
    );
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      ['person_unavailabilities', rowId, dartPeerColumn, 2000000, 'peer'],
    );

    peopleBloc.add(
      OcptResourcesUnavailabilityUpdatedEvent(
        id: rowId,
        startDate: opened.startDate,
        endDate: opened.endDate,
        slot: slot,
        startMinute: opened.startMinute,
        endMinute: opened.endMinute,
        reason: reason,
        bases: {
          'startDate': opened.startDate.millisecondsSinceEpoch,
          'endDate': opened.endDate.millisecondsSinceEpoch,
          'slot': opened.slot,
          'startMinute': opened.startMinute,
          'endMinute': opened.endMinute,
          'reason': opened.reason,
        },
      ),
    );
    await peopleBloc.flushPendingWrites();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await bloc.reload({OcptResourcesReloadScope.snapshot});

    return bloc.state.selectedPerson!.unavailabilities.single;
  }

  test('a row saved after a peer wrote another column keeps the peer value', () async {
    final stored = await saveRowAfterPeer(
      peerColumn: 'reason',
      peerValue: 'peer reason',
      dartPeerColumn: 'reason',
      slot: OcptDayPartSlot.morning,
      reason: 'seed',
    );

    expect(stored.slot, OcptDayPartSlot.morning);
    expect(stored.reason, 'peer reason');
    expect(await conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
    expect(await conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
  });

  test('a row saved over the column a peer wrote keeps both values', () async {
    final stored = await saveRowAfterPeer(
      peerColumn: 'reason',
      peerValue: 'peer reason',
      dartPeerColumn: 'reason',
      slot: OcptDayPartSlot.fullDay,
      reason: 'my reason',
    );

    expect(stored.reason, 'my reason');
    final long =
        await conflictsOf(OcptSyncConflictKind.fieldOverwritten) +
        await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer reason'));
  });
}
