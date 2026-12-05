// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_replaced_value_recorder.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_coupled_columns.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_diff.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_version.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';

/// Resolve the device id a domain service's own writes stamp with, once per write rather than
/// baked in at construction: `OcptPropertiesManager.loadOrCreateDeviceId` is the only
/// implementation the app ships, injected into a service exactly the way it already takes every
/// other collaborator — a constructor parameter, defaulting to nothing so a caller can never
/// forget to wire it — and a test hands in a fixed id instead.
typedef OcptDeviceIdGetter = Future<String> Function();

/// Write a row into a synchronised table and stamp exactly the columns it actually changed, from
/// inside an already-open transaction.
///
/// This is the row-stamping machinery of `docs/adr/0010-sync-ready-data-model-prerequisites.md`,
/// factored out of `OcptProjectVersionsService.restoreVersion` — its restore was the first writer
/// of a `row_field_versions` stamp, and the changeset engine of
/// `OcptChangesetService` (`docs/architecture/sync.md`) makes an ordinary domain-service write
/// the second: both need the very same three things, "what changed", "what version does that
/// change carry" and "batch the stamps rather than writing one row at a time", so this is where
/// they live once. Everything in [ocptChangedColumnNames] and [ocptNextRowStampVersion] — the pure
/// halves of the same rule — is deliberately kept out of this class, in `lib/models/rules/`, so
/// they can be tested with no database at all.
///
/// `version` is a **device-local Lamport clock**, one per instance rather than one per stamped
/// column: [seed] reads the highest version this device has ever recorded anywhere in
/// `row_field_versions`, and every column any [writeAndStamp] call touches during this instance's
/// lifetime is stamped with that same next tick, computed once and reused — never a fresh bump per
/// column. Because the clock starts at or above every version already on record, that one tick is
/// still strictly above the prior version of every column it lands on, so the per-column ordering a
/// merge relies on is unaffected; what changes is that a device's own stamps now strictly increase
/// transaction over transaction, which is exactly what lets the changeset engine's outbox ask
/// "`deviceId == me AND version > relayWatermark`" and get back every local edit a relay hasn't
/// seen yet, in the order it happened.
///
/// One instance covers one transaction: [seed] it once, hand it to every table write that
/// transaction makes — [writeAndStamp] for a single row, or a caller's own loop that calls
/// [writeAndStamp] once per row — and [flush] it exactly once, at the end, after every write has
/// been recorded. A write whose caller passes `null` for the accumulator records nothing, and so
/// does a column the synchronised-table rule keeps local to each replica
/// (`ocptSynchronisedLocalColumns`, `scenes.char_start` and `scenes.char_end`): the row is written
/// whole, and only its other columns are stamped.
class OcptRowStampService extends AbsWithLifeCycle {
  /// The device id every stamp this instance writes carries: this replica's own.
  final String deviceId;

  /// The highest version tick this device has reached so far: what [seed] read off the whole
  /// project, raised further by any [raiseFloor] call, and by nothing else — a stamp this instance
  /// hands out reads it but never advances it further, since every one of them shares the single
  /// tick [_version] already reserved.
  int _clock;

  /// The one tick every stamp this instance writes shares, computed the first time [_stamp] is
  /// asked for one and memoized from then on: this is what makes every column touched by this
  /// transaction, however many [writeAndStamp] calls that takes, carry the same version.
  int? _version;

  /// The stamps written so far, waiting for [flush].
  final List<OcptRowFieldVersionsTableCompanion> _pending;

  /// Tell whether a stamp was handed out and waits for [flush]: whether this instance wrote
  /// anything.
  bool get hasStamps => _pending.isNotEmpty;

  /// Get the one tick every stamp this instance writes carries, reserving it when no stamp has been
  /// written yet: what a row records of the moment its author wrote it, such as the version of a
  /// screenplay revision, so that it orders against the stamps of the same transaction.
  int get version => _version ??= ocptNextRowStampVersion(_clock);

  /// Create a service for [deviceId] whose clock starts at [_clock], with nothing pending.
  OcptRowStampService._({required this.deviceId, required this._clock})
    : _pending = <OcptRowFieldVersionsTableCompanion>[];

  /// Raise this device's clock to at least the version each of [floorStamps] carries, through
  /// [ocptMergedRowStampFloor].
  ///
  /// This is what a restore uses to fold the version's own stamps in as a floor, never as a value
  /// written verbatim: the version being restored may itself carry a stamp above what the working
  /// copy holds — a device that pushed a change, then had that very version restored to it — and
  /// [writeAndStamp] must still leave every column it touches strictly above that stamp, not merely
  /// above the working copy's own. See `OcptProjectVersionsService._applyPayload`. Calling this
  /// after [_version] has already been reserved would leave stamps already handed out behind the
  /// raised clock, so a caller folds every floor in before its first [writeAndStamp] call — exactly
  /// how `_applyPayload` uses it, right after [seed] and before any restore write.
  void raiseFloor(Iterable<OcptRowFieldVersionRow> floorStamps) {
    for (final stamp in floorStamps) {
      _clock = ocptMergedRowStampFloor(_clock, stamp.version);
    }
  }

  /// Stamp every column of [row] — the row [rowId] of [table], already in the database — as
  /// written now, for a row that was written before anything stamped its table.
  void stampExistingRow<D extends DataClass>({
    required TableInfo<Table, D> table,
    required String rowId,
    required D row,
  }) => _stampNamed(tableName: table.actualTableName, rowId: rowId, columnNames: row.toJson().keys);

  /// Stamp [columnNames] (spelt as a stamp spells them) of the row [rowId] of the table
  /// [tableName] as written, now, by [deviceId]: for a write made in raw SQL, which no
  /// [writeAndStamp] saw.
  void stampColumns({
    required String tableName,
    required String rowId,
    required Iterable<String> columnNames,
  }) => _stampNamed(tableName: tableName, rowId: rowId, columnNames: columnNames);

  /// Write every stamp handed out since this instance was seeded into [database].
  Future<void> flush(OcptProjectDatabase database) async {
    if (_pending.isEmpty) {
      return;
    }

    await database.batch(
      (batch) => batch.insertAllOnConflictUpdate(database.ocptRowFieldVersionsTable, _pending),
    );
  }

  /// Stamp [columnNames] of the row [rowId] of [table] as written, now, by [deviceId] — every one
  /// of them carrying [_version], this instance's single shared tick.
  void _stamp({
    required TableInfo<Table, DataClass> table,
    required String rowId,
    required Iterable<String> columnNames,
    Set<String> floorColumns = const {},
  }) => _stampNamed(
    tableName: table.actualTableName,
    rowId: rowId,
    columnNames: columnNames,
    floorColumns: floorColumns,
  );

  /// Stamp [columnNames] of the row [rowId] of the table named [tableName], as [_stamp] does.
  void _stampNamed({
    required String tableName,
    required String rowId,
    required Iterable<String> columnNames,
    Set<String> floorColumns = const {},
  }) {
    for (final columnName in columnNames) {
      if (ocptIsLocalColumn(tableName, columnName)) {
        // A column local to each replica is written, never stamped: nothing of it is pushed.
        continue;
      }

      _pending.add(
        OcptRowFieldVersionsTableCompanion.insert(
          targetTableName: tableName,
          rowId: rowId,
          columnName: columnName,
          version: floorColumns.contains(columnName) ? ocptFloorStampVersion : version,
          deviceId: deviceId,
        ),
      );
    }
  }

  /// Seed a new instance from the highest version [database] currently holds anywhere in
  /// `row_field_versions`, to be written by [deviceId].
  ///
  /// This alone is everything an ordinary domain-service write needs: the clock starts at or above
  /// every version the device has ever seen, local or merged-in. [raiseFloor] is the one extra step
  /// a restore owes on top, to fold a version payload's own carried stamps into that same clock
  /// before anything is written.
  static Future<OcptRowStampService> seed({
    required OcptProjectDatabase database,
    required String deviceId,
  }) async {
    final table = database.ocptRowFieldVersionsTable;
    final maxVersion = table.version.max();

    final row = await (database.selectOnly(table)..addColumns([maxVersion])).getSingleOrNull();

    return OcptRowStampService._(deviceId: deviceId, clock: row?.read(maxVersion) ?? 0);
  }

  /// Write [next] into [table] of [database], in place of [current] — or as a fresh row when
  /// [current] is `null` — and, when [stamps] is given, stamp exactly the columns that changed
  /// under [rowId].
  ///
  /// [current] being `null` means every column [next] carries is new, so every one of them is
  /// stamped; otherwise only the columns [ocptChangedColumnNames] finds different are written and
  /// stamped, and a call whose [next] would change nothing writes and stamps nothing at all — which
  /// is also how a tombstone-in-place is expressed: a caller passes the leftover row as [current]
  /// and its own tombstoned copy as [next], and only the tombstone column (or whichever few columns
  /// that copy actually flips) ends up written and stamped.
  ///
  /// [stamps] is `null` for a write no merge ever needs to see: the row is still written, simply
  /// with nothing recorded about it in `row_field_versions`.
  ///
  /// [floorColumns] (by Dart column name) are, for a creation only, the columns nobody typed in:
  /// stamped at the floor (`ocptFloorStampVersion`) instead of the tick of the transaction. A
  /// creation under a deterministic id (a link of a pair, a role of a character of the text) is
  /// written by every replica that meets the same fact, so what it says of a default must never
  /// beat what a person typed in the same row, whichever ticks the replicas have reached; only
  /// the identity of the row and what was supplied compete.
  ///
  /// [bases] (by Dart column name) are the values the edit started from, completed by the ones
  /// `ocptRunWithEditBases` carries for this row. A changed column whose stored value is neither
  /// its base nor the new value was written by someone else since the edit began: when another
  /// device stamped it, the value this write replaces is recorded (`OcptReplacedValueRecorder`),
  /// and a column only this device ever wrote records nothing, so a lone person never meets a
  /// conflict with themselves. The columns of a coupled group (`ocptCoupledColumns`) are written
  /// together: when one of them is, the others are written from the person's values too.
  static Future<void> writeAndStamp<D extends DataClass>({
    required OcptProjectDatabase database,
    required TableInfo<Table, D> table,
    required String rowId,
    required D? current,
    required D next,
    required OcptRowStampService? stamps,
    Map<String, Object?>? bases,
    Set<String> floorColumns = const {},
  }) async {
    if (current == null) {
      await database.into(table).insert(_fullyPresentCompanion(next));
      stamps?._stamp(
        table: table,
        rowId: rowId,
        columnNames: next.toJson().keys,
        floorColumns: floorColumns,
      );
      return;
    }

    final changedColumnNames = ocptChangedColumnNames(from: current.toJson(), to: next.toJson());
    if (changedColumnNames.isEmpty) {
      return;
    }

    final allBases = {...?ocptCurrentEditBases()?[(table.actualTableName, rowId)], ...?bases};
    assert(
      allBases.keys.every(current.toJson().containsKey),
      'The bases of ${table.actualTableName} name a column that is no key of its row: '
      '${allBases.keys.where((key) => !current.toJson().containsKey(key))}',
    );
    if (allBases.isEmpty) {
      await database.into(table).insertOnConflictUpdate(_fullyPresentCompanion(next));
      stamps?._stamp(table: table, rowId: rowId, columnNames: changedColumnNames);
      return;
    }

    // A column whose new value is its base is one the person did not change: what another device
    // wrote there stays, and is not stamped. A column this device wrote itself, or nobody stamped,
    // is the person's own to change back, whatever the base says.
    final nextJson = next.toJson();
    final kept = <String>{};
    if (stamps != null) {
      for (final column in changedColumnNames) {
        if (!allBases.containsKey(column) ||
            !ocptSameFieldValue(nextJson[column], allBases[column])) {
          continue;
        }
        final stamp =
            await (database.select(database.ocptRowFieldVersionsTable)..where(
                  (stamp) =>
                      stamp.targetTableName.equals(table.actualTableName) &
                      stamp.rowId.equals(rowId) &
                      stamp.columnName.equals(column),
                ))
                .getSingleOrNull();
        if (stamp != null &&
            stamp.deviceId != stamps.deviceId &&
            stamp.version != ocptFloorStampVersion) {
          kept.add(column);
        }
      }
    }
    // A group of coupled columns is written whole or not at all: one of its columns written from
    // the person's values takes the others with it, whatever a peer wrote there.
    for (final column in changedColumnNames.where((column) => !kept.contains(column)).toList()) {
      kept.removeAll(ocptCoupledColumnsOf(table.actualTableName, column));
    }
    final written = changedColumnNames.where((column) => !kept.contains(column)).toList();
    if (written.isEmpty) {
      return;
    }

    if (stamps != null) {
      await _recordReplacedByStaleBases(
        database: database,
        tableName: table.actualTableName,
        rowId: rowId,
        current: current.toJson(),
        next: nextJson,
        currentRaw: _rawValuesOf(database, table, current),
        nextRaw: _rawValuesOf(database, table, next),
        changedColumnNames: written,
        bases: allBases,
        stamps: stamps,
      );
    }

    Insertable<D> insertable = _fullyPresentCompanion(next);
    if (kept.isNotEmpty) {
      final columns = Map.of(insertable.toColumns(false));
      final currentColumns = _fullyPresentCompanion(current).toColumns(false);
      for (final column in table.$columns) {
        if (kept.contains(ocptDartFieldName(column.name))) {
          columns[column.name] = currentColumns[column.name]!;
        }
      }
      insertable = RawValuesInsertable<D>(columns);
    }

    await database.into(table).insertOnConflictUpdate(insertable);
    stamps?._stamp(table: table, rowId: rowId, columnNames: written);
  }

  /// Record what a write of [changedColumnNames] replaces although it did not start from it:
  /// the columns [bases] names whose stored value in [current] is neither the base nor the one in
  /// [next], and that another device stamped.
  static Future<void> _recordReplacedByStaleBases({
    required OcptProjectDatabase database,
    required String tableName,
    required String rowId,
    required Map<String, Object?> current,
    required Map<String, Object?> next,
    required Map<String, Object?> currentRaw,
    required Map<String, Object?> nextRaw,
    required Iterable<String> changedColumnNames,
    required Map<String, Object?> bases,
    required OcptRowStampService stamps,
  }) async {
    final stale = [
      for (final column in changedColumnNames)
        if (bases.containsKey(column) &&
            !ocptIsLocalColumn(tableName, column) &&
            !ocptSameFieldValue(current[column], bases[column]) &&
            !ocptSameFieldValue(current[column], next[column]))
          column,
    ];
    if (stale.isEmpty ||
        await OcptReplacedValueRecorder.isAboutErasedPerson(
          database: database,
          tableName: tableName,
          rowId: rowId,
          row: current,
        )) {
      return;
    }

    for (final column in stale) {
      final stamp =
          await (database.select(database.ocptRowFieldVersionsTable)..where(
                (stamp) =>
                    stamp.targetTableName.equals(tableName) &
                    stamp.rowId.equals(rowId) &
                    stamp.columnName.equals(column),
              ))
              .getSingleOrNull();
      if (stamp == null ||
          stamp.deviceId == stamps.deviceId ||
          stamp.version == ocptFloorStampVersion) {
        continue;
      }

      await OcptReplacedValueRecorder.record(
        database: database,
        stamps: stamps,
        tableName: tableName,
        rowId: rowId,
        column: column,
        replaced: currentRaw[column],
        value: nextRaw[column],
      );
    }
  }

  /// Get the raw SQL cell values [row] is stored as, by Dart column name: what the conflicts record
  /// and show, a date as the text it is stored as and an enumeration as the name its converter
  /// stores, where `toJson` would give a number of milliseconds or the enumeration itself.
  static Map<String, Object?> _rawValuesOf<D extends DataClass>(
    OcptProjectDatabase database,
    TableInfo<Table, D> table,
    D row,
  ) {
    final context = GenerationContext.fromDb(database);
    final columns = _fullyPresentCompanion(row).toColumns(false);

    return {
      for (final column in table.$columns)
        ocptDartFieldName(column.name): switch (columns[column.name]) {
          final Variable<Object> variable => variable.mapToSimpleValue(context),
          _ => null,
        },
    };
  }

  /// Get [row] seen as an `UpdateCompanion` with every column marked present — even the null ones —
  /// which every generated row class provides as `toCompanion(false)` but which, like the
  /// `Insertable` cast it replaces, [DataClass] itself doesn't declare, so calling it generically
  /// still needs a dynamic invocation.
  ///
  /// This is what [writeAndStamp] writes through rather than [row] itself: `insertOnConflictUpdate`
  /// reads a plain `DataClass`'s null columns as *absent*, not as `null` — its own doc comment
  /// says as much, "columns from the old row that are not present on entity are unchanged" — so a
  /// column [row] means to clear would silently keep whatever the row being replaced already held.
  /// A companion built with `toCompanion(false)` has no such ambiguity: every column is `Value(x)`,
  /// `Value(null)` included, never `Value.absent()`. The same holds for a fresh insert, so a column
  /// [row] leaves null is written as `NULL`, never left for a column default to fill in behind its
  /// back.
  static UpdateCompanion<D> _fullyPresentCompanion<D extends DataClass>(D row) =>
      (row as dynamic).toCompanion(false) as UpdateCompanion<D>;
}
