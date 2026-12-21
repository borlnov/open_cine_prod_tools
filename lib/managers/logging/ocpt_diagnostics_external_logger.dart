// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_level.dart';

/// The logger category `OcptDiagnosticsManager` forwards its own entries under: a line logged under
/// it is already in the buffer, and [OcptDiagnosticsExternalLogger] lets it by.
const ocptDiagnosticsLoggerCategory = 'diagnostics';

/// The callback receiving one warning or error the app logged.
typedef OcptDiagnosticsLogged = void Function({
  required OcptDiagnosticsLevel level,
  required String message,
  String? source,
});

/// A [MixinExternalLogger] handing every warning and error the app logs to [onLogged], so the
/// diagnostics screen lists them beside the sync entries — what `OcptDiagnosticsManager`
/// registers on the logger manager.
///
/// Only the warning, error and fatal levels are handed over, whatever the configured level of
/// the other loggers. A line logged under [ocptDiagnosticsLoggerCategory] is dropped: it is one
/// of the buffer's own entries coming back through the logger. An entry stays readable in a list:
/// it keeps the first line of the message (and of the error, when there is one) and drops the
/// stack trace, which the log file holds.
class OcptDiagnosticsExternalLogger
    with MixinWithLifeCycleDispose, MixinWithLifeCycle, MixinExternalLogger {
  /// Called with each entry this logger keeps.
  final OcptDiagnosticsLogged onLogged;

  /// The minimum level, kept so the getter answers what the setter was given.
  LogsLevel _minLevel;

  /// Get the minimum level this logger hands over.
  @override
  LogsLevel get minLevel => _minLevel;

  /// Set the minimum level this logger hands over, which is never below the warning level.
  @override
  set minLevel(LogsLevel value) =>
      _minLevel = value.index < LogsLevel.warn.index ? LogsLevel.warn : value;

  /// Class constructor
  OcptDiagnosticsExternalLogger({required this.onLogged}) : _minLevel = LogsLevel.warn;

  /// {@macro act_logger_manager.MixinExternalLogger.log}
  @override
  void log({
    // We don't know the type of the objects we pass to the log messages
    // ignore: avoid_annotating_with_dynamic
    required dynamic message,
    required LogsLevel level,
    // We don't know the type of the objects we pass to the log messages
    // ignore: avoid_annotating_with_dynamic
    dynamic error,
    StackTrace? stackTrace,
    List<String>? categories,
    DateTime? time,
  }) {
    if (!wouldBeLogged(level: level, categories: categories)) {
      return;
    }

    onLogged(
      level: level == LogsLevel.warn ? OcptDiagnosticsLevel.warning : OcptDiagnosticsLevel.error,
      message: _firstLine(message, error),
      source: categories == null || categories.isEmpty ? null : categories.join('/'),
    );
  }

  /// {@macro act_logger_manager.MixinExternalLogger.wouldBeLogged}
  @override
  bool wouldBeLogged({required LogsLevel level, List<String>? categories}) =>
      level.index >= _minLevel.index &&
      level.index <= LogsLevel.fatal.index &&
      !(categories?.contains(ocptDiagnosticsLoggerCategory) ?? false);

  /// Get the first line of [message], followed by the first line of [error] when it adds to it.
  static String _firstLine(
    // We don't know the type of the objects we pass to the log messages
    // ignore: avoid_annotating_with_dynamic
    dynamic message,
    // We don't know the type of the objects we pass to the log messages
    // ignore: avoid_annotating_with_dynamic
    dynamic error,
  ) {
    final text = _firstLineOf(message);
    if (error == null) {
      return text;
    }

    final errorText = _firstLineOf(error);

    return errorText.isEmpty || text.contains(errorText) ? text : '$text: $errorText';
  }

  /// Get the first line of [value]'s text.
  static String _firstLineOf(
    // We don't know the type of the objects we pass to the log messages
    // ignore: avoid_annotating_with_dynamic
    dynamic value,
  ) => value.toString().split('\n').first.trim();
}
