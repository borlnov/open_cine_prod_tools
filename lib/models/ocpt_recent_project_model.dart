// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';

/// The maximum number of projects kept in the list of recently opened projects.
const ocptMaxRecentProjects = 10;

/// Represent a project the user has recently opened, so it can be listed and reopened quickly.
class OcptRecentProjectModel extends Equatable {
  /// The category this class logs under.
  static const _loggerCategory = "recent_project_model";

  /// This is the key used to stringify or parse the [path] from a JSON object
  static const _pathKey = "path";

  /// This is the key used to stringify or parse the [name] from a JSON object
  static const _nameKey = "name";

  /// This is the key used to stringify or parse the [lastOpenedAt] from a JSON object
  static const _lastOpenedAtKey = "lastOpenedAt";

  /// This is the key used to stringify or parse the [episodeCount] from a JSON object
  static const _episodeCountKey = "episodeCount";

  /// The absolute path to the project file on disk.
  final String path;

  /// The display name of the project.
  final String name;

  /// The date and time at which the project was last opened.
  final DateTime lastOpenedAt;

  /// How many live episodes this project held the last time it was open, or null when nobody has
  /// recorded one yet — an entry written by an older version of the app. Null draws no badge on
  /// the home page's project card, exactly as a count of 1 does: it is not read as "one episode",
  /// it is read as "unknown", and a default of 1 would state something nobody actually recorded.
  final int? episodeCount;

  /// Class constructor
  const OcptRecentProjectModel({
    required this.path,
    required this.name,
    required this.lastOpenedAt,
    this.episodeCount,
  });

  /// Copy the current project and update the given elements
  OcptRecentProjectModel copyWith({
    String? path,
    String? name,
    DateTime? lastOpenedAt,
    int? episodeCount,
    bool forceEpisodeCountValue = false,
  }) => OcptRecentProjectModel(
    path: path ?? this.path,
    name: name ?? this.name,
    lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
    episodeCount: episodeCount ?? (forceEpisodeCountValue ? null : this.episodeCount),
  );

  /// Transform the element to a JSON object
  Map<String, dynamic> toJson() => {
    _pathKey: path,
    _nameKey: name,
    _lastOpenedAtKey: lastOpenedAt.toIso8601String(),
    if (episodeCount != null) _episodeCountKey: episodeCount,
  };

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptRecentProjectModel(path: $path, name: $name, lastOpenedAt: $lastOpenedAt, "
      "episodeCount: $episodeCount)";

  /// Parse the given [json] to a [OcptRecentProjectModel] object
  ///
  /// Returns null if the given [json] doesn't hold the expected keys or if one of its values
  /// can't be cast to the expected type.
  static OcptRecentProjectModel? fromJson(Map<String, dynamic> json) {
    final pathResult = JsonUtility.getOnePrimaryElement<String>(
      json: json,
      key: _pathKey,
      logger: _createLogger(),
    );

    final nameResult = JsonUtility.getOnePrimaryElement<String>(
      json: json,
      key: _nameKey,
      logger: _createLogger(),
    );

    final lastOpenedAtResult = JsonUtility.getOneElement<DateTime, String>(
      json: json,
      key: _lastOpenedAtKey,
      castValueFunc: DateTime.tryParse,
      logger: _createLogger(),
    );

    // canBeUndefined: an entry written by an older version of the app never recorded this key at
    // all, which must parse as null rather than fail the whole entry.
    final episodeCountResult = JsonUtility.getOnePrimaryElement<int>(
      json: json,
      key: _episodeCountKey,
      canBeUndefined: true,
      logger: _createLogger(),
    );

    if (pathResult.isError ||
        nameResult.isError ||
        lastOpenedAtResult.isError ||
        episodeCountResult.isError) {
      _createLogger().w(
        "A problem occurred when tried to get the recent project from the given JSON",
      );
      return null;
    }

    return OcptRecentProjectModel(
      path: pathResult.value!,
      name: nameResult.value!,
      lastOpenedAt: lastOpenedAtResult.value!,
      episodeCount: episodeCountResult.value,
    );
  }

  /// Build the logger this class writes to.
  ///
  /// Built on every use rather than held: a model has no life cycle to release a logger with, and
  /// the global logger it is built over can be replaced.
  static LogsHelper _createLogger() => LogsHelper(category: _loggerCategory);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path, name, lastOpenedAt, episodeCount];
}
