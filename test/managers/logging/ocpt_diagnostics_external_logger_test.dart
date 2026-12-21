// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_diagnostics_external_logger.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_external_logger_key.dart';
import 'package:open_cine_prod_tools/managers/ocpt_diagnostics_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_level.dart';

/// A [LoggerManager] keeping the external loggers it is handed, so a test can write to them as
/// the real logger does, without booting the logging stack.
class _RecordingLoggerManager extends LoggerManager {
  /// Every logger added so far, keyed by the key it was added under.
  final Map<Enum, MixinExternalLogger> added = {};

  /// Class constructor
  _RecordingLoggerManager() : super(loggerConfigGetter: () => throw UnimplementedError());

  /// Record [externalLogger] under [loggerKey].
  @override
  Future<void> addExternalLogger(Enum loggerKey, MixinExternalLogger externalLogger) async {
    await externalLogger.initLifeCycle();
    added[loggerKey] = externalLogger;
  }

  /// Forget the logger held under [loggerKey] and dispose it.
  @override
  Future<void> removeExternalLogger(Enum loggerKey) async {
    await added.remove(loggerKey)?.disposeLifeCycle();
  }
}

/// Run the tests of [OcptDiagnosticsExternalLogger] and of its registration by the manager.
void main() {
  late _RecordingLoggerManager loggerManager;
  late OcptDiagnosticsManager manager;

  /// Write one line to the logger the manager registered, as the app's logger would.
  void logLine(LogsLevel level, String message, {Object? error, List<String>? categories}) {
    loggerManager.added[OcptExternalLoggerKey.diagnostics]!.log(
      message: message,
      level: level,
      error: error,
      categories: categories,
    );
  }

  setUp(() async {
    loggerManager = _RecordingLoggerManager();
    manager = OcptDiagnosticsManager(loggerManager: loggerManager);
    await manager.initLifeCycle();
  });

  tearDown(() => manager.disposeLifeCycle());

  group('OcptDiagnosticsManager registration', () {
    test('registers the diagnostics logger and removes it on dispose', () async {
      expect(loggerManager.added.keys, contains(OcptExternalLoggerKey.diagnostics));

      await manager.disposeLifeCycle();

      expect(loggerManager.added, isEmpty);
    });
  });

  group('OcptDiagnosticsExternalLogger', () {
    test('lists a warning with its level and the logger it came from', () {
      logLine(LogsLevel.warn, 'The selected file: P1.JPG, has not one of the allowed extension');

      final entry = manager.entries.single;
      expect(entry.category, OcptDiagnosticsCategory.application);
      expect(entry.level, OcptDiagnosticsLevel.warning);
      expect(entry.message, startsWith('The selected file: P1.JPG'));
      expect(entry.source, isNull);
    });

    test('lists an error under its categories, joined', () {
      logLine(LogsLevel.error, 'boom', categories: ['resources', 'people']);

      final entry = manager.entries.single;
      expect(entry.level, OcptDiagnosticsLevel.error);
      expect(entry.source, 'resources/people');
    });

    test('lists a fatal line as an error', () {
      logLine(LogsLevel.fatal, 'down');

      expect(manager.entries.single.level, OcptDiagnosticsLevel.error);
    });

    test('keeps info, debug and trace out', () {
      logLine(LogsLevel.info, 'hello');
      logLine(LogsLevel.debug, 'hello');
      logLine(LogsLevel.trace, 'hello');

      expect(manager.entries, isEmpty);
    });

    test('keeps the first line of a message and of its error', () {
      logLine(LogsLevel.warn, 'failed\nsecond line', error: StateError('bad\nmore'));

      expect(manager.entries.single.message, 'failed: Bad state: bad');
    });

    test('does not take back a line logged under the diagnostics category', () {
      logLine(LogsLevel.error, '[sync] offline', categories: [ocptDiagnosticsLoggerCategory]);

      expect(manager.entries, isEmpty);
    });

    test('a sync entry is listed once', () {
      manager.record(
        category: OcptDiagnosticsCategory.sync,
        level: OcptDiagnosticsLevel.warning,
        message: 'offline: project=p',
      );

      expect(manager.entries, hasLength(1));
      expect(manager.entries.single.category, OcptDiagnosticsCategory.sync);
    });

    test('keeps the buffer cap', () {
      for (var i = 0; i < ocptDiagnosticsBufferCap + 3; i++) {
        logLine(LogsLevel.warn, 'warning-$i');
      }

      expect(manager.entries, hasLength(ocptDiagnosticsBufferCap));
      expect(manager.entries.first.message, 'warning-3');
    });

    test('never lets its minimum level fall below warning', () {
      final logger = loggerManager.added[OcptExternalLoggerKey.diagnostics]!;
      logger.minLevel = LogsLevel.all;

      expect(logger.minLevel, LogsLevel.warn);
    });
  });
}
