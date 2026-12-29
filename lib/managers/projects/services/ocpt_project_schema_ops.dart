// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:sqlite3/sqlite3.dart';

/// Strip the schema of a project file received from somebody else of what would run by itself.
/// Static, since it holds nothing.
abstract final class OcptProjectSchemaOps {
  /// Drop every trigger and view of the database at [projectFilePath]. The app declares neither,
  /// and a trigger of a received file would run on the app's own writes and undo what they keep
  /// out, an address of a file of this computer among it (ADR 0046).
  ///
  /// The file is opened through raw `sqlite3`: opening it through drift would migrate it, and run
  /// its triggers while doing so. Throws when the schema cannot be read or one cannot be dropped.
  static void dropTriggersAndViews(String projectFilePath) {
    final database = sqlite3.open(projectFilePath);
    try {
      // As every connection writing a project file does.
      database.execute('PRAGMA secure_delete = ON');
      // The triggers first: those of a view go with it.
      for (final type in const ["trigger", "view"]) {
        final rows = database.select("SELECT name FROM sqlite_master WHERE type = ?", [type]);
        for (final row in rows) {
          final name = (row["name"] as String).replaceAll('"', '""');
          database.execute('DROP ${type.toUpperCase()} "$name"');
        }
      }
    } finally {
      database.dispose();
    }
  }
}
