// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ocpt_sync_history_erasure_test_doubles.dart';
import 'services/ocpt_field_conflict_test_doubles.dart';

/// The entry point SQLite calls on every connection it opens: the connection, the message and the
/// interface of the extension.
typedef _EntryPoint = Int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>);

/// The call that runs a statement on a connection.
typedef _Exec = int Function(
  Pointer<Void>,
  Pointer<Uint8>,
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Void>,
);

/// Run the tests of what the project file of a device keeps of a deleted person.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptHistoryEnvironment environment;

  // The library the tests run on overwrites what it deletes unless told not to, and the one the
  // app ships does not: every connection is opened here as the app's library opens it.
  final library = DynamicLibrary.open('libsqlite3.so');
  final exec = library
      .lookupFunction<
        Int Function(Pointer<Void>, Pointer<Uint8>, Pointer<Void>, Pointer<Void>, Pointer<Void>),
        _Exec
      >('sqlite3_exec');
  final allocate = library
      .lookupFunction<Pointer<Uint8> Function(Int), Pointer<Uint8> Function(int)>('sqlite3_malloc');
  final statement = utf8.encode('PRAGMA secure_delete = OFF');
  final sql = allocate(statement.length + 1);
  sql.asTypedList(statement.length + 1)
    ..setAll(0, statement)
    ..[statement.length] = 0;
  final entryPoint = NativeCallable<_EntryPoint>.isolateLocal(
    (Pointer<Void> database, Pointer<Void> message, Pointer<Void> api) =>
        exec(database, sql, nullptr, nullptr, nullptr),
    exceptionalReturn: 1,
  );

  setUpAll(() async {
    sqlite3.ensureExtensionLoaded(SqliteExtension(entryPoint.nativeFunction.cast()));
    environment = await OcptHistoryEnvironment.start();
  });
  tearDownAll(() {
    library.lookupFunction<Void Function(), void Function()>('sqlite3_reset_auto_extension')();
    entryPoint.close();
    library.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>(
      'sqlite3_free',
    )(sql);
  });
  setUp(() => environment.open());
  tearDown(() => environment.close());

  /// Get the secrets of the person still among the bytes of the project file at [path], or of
  /// what SQLite keeps beside it.
  Set<String> leftIn(String path) {
    final texts = [
      for (final suffix in const ['', '-wal', '-journal'])
        if (File('$path$suffix').existsSync())
          latin1.decode(File('$path$suffix').readAsBytesSync()),
    ];

    return {
      for (final secret in ocptHistorySecrets)
        if (texts.any((text) => text.contains(secret))) secret,
    };
  }

  test('the bytes of a deleted person leave the file of every device that hears of it', () async {
    final server = await environment.relay('one');
    addTearDown(server.stop);
    final a = await environment.firstDevice(server);
    await a.addPerson();
    // Long notes, kept at the end of the row: the blanked row then fits in the room they held,
    // and leaves the start of the old one, the name and the number, as it was.
    await a.replica.setColumns('people', ocptHistoryPersonId, {'notes': 'n' * 600});
    // Others written after, so that the person's row is not the last one of its page.
    for (var i = 0; i < 5; i++) {
      await a.replica.insertRow(
        a.database.ocptPeopleTable,
        'other-$i',
        OcptPeopleTableCompanion.insert(id: 'other-$i', firstName: const Value('Grace')),
      );
    }
    await a.sync(server);
    final b = await a.copy('b');
    expect(leftIn(b.path), ocptHistorySecrets.toSet(), reason: 'the search finds them');

    await a.deletePerson();
    await a.sync(server);
    await b.sync(server);
    await a.close();
    await b.close();

    expect(leftIn(a.path), isEmpty);
    expect(leftIn(b.path), isEmpty);
  });
}
