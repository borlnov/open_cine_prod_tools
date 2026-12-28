// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';
import 'package:path/path.dart' as p;

/// A project this device joined, as its own settings remember it: never the project file, which
/// somebody else made (ADR 0046).
class OcptJoinedProjectModel extends Equatable {
  /// The category this class logs under.
  static const _loggerCategory = "joined_project_model";

  /// The key of [path] in a JSON object.
  static const _pathKey = "path";

  /// The key of [projectId] in a JSON object.
  static const _projectIdKey = "projectId";

  /// The key of [screenplayIds] in a JSON object.
  static const _screenplayIdsKey = "screenplayIds";

  /// The path of the project file, or the empty string once another project took its place.
  final String path;

  /// The relay-side id of the project.
  final String projectId;

  /// The ids of the screenplays the project file held: what still tells the project once it is
  /// neither shared nor where it was, since no change received alters or removes one. Empty in an
  /// entry stored without them.
  final List<String> screenplayIds;

  /// Class constructor
  const OcptJoinedProjectModel({
    required this.path,
    required this.projectId,
    this.screenplayIds = const [],
  });

  /// Get this entry with its path replaced by [path].
  OcptJoinedProjectModel withPath(String path) =>
      OcptJoinedProjectModel(path: path, projectId: projectId, screenplayIds: screenplayIds);

  /// Get this entry holding [others] as well as its own screenplays.
  OcptJoinedProjectModel withScreenplayIds(Iterable<String> others) => OcptJoinedProjectModel(
    path: path,
    projectId: projectId,
    screenplayIds: {...screenplayIds, ...others}.toList(),
  );

  /// Tell whether [other] names the same place as this entry: an empty [path] names none.
  bool isAt(String other) => path.isNotEmpty && p.canonicalize(path) == p.canonicalize(other);

  /// Tell whether [others] holds one of [screenplayIds].
  bool holdsOneOf(Iterable<String> others) => others.any(screenplayIds.contains);

  /// Transform the element to a JSON object.
  Map<String, dynamic> toJson() => {
    _pathKey: path,
    _projectIdKey: projectId,
    _screenplayIdsKey: screenplayIds,
  };

  /// Get a string representation of the object, which says nothing of where the project is.
  @override
  String toString() => "OcptJoinedProjectModel(projectId: $projectId)";

  /// Parse the given [json], or answer null when it does not hold the path and the id as text,
  /// or holds screenplay ids that are not a list of texts.
  static OcptJoinedProjectModel? fromJson(Map<String, dynamic> json) {
    final logger = LogsHelper(category: _loggerCategory);
    final pathResult = JsonUtility.getOnePrimaryElement<String>(
      json: json,
      key: _pathKey,
      logger: logger,
    );
    final projectIdResult = JsonUtility.getOnePrimaryElement<String>(
      json: json,
      key: _projectIdKey,
      logger: logger,
    );
    final screenplayIds = json[_screenplayIdsKey] ?? const <dynamic>[];
    if (pathResult.isError ||
        projectIdResult.isError ||
        screenplayIds is! List<dynamic> ||
        screenplayIds.any((id) => id is! String)) {
      return null;
    }

    return OcptJoinedProjectModel(
      path: pathResult.value!,
      projectId: projectIdResult.value!,
      screenplayIds: screenplayIds.cast<String>(),
    );
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path, projectId, screenplayIds];
}

/// The projects this device joined, as they were read once.
class OcptJoinedProjects extends Equatable {
  /// The entries, in the order they were added.
  final List<OcptJoinedProjectModel> entries;

  /// Whether every project counts as joined, as once the stored list could not be read in full.
  final bool isEveryProjectJoined;

  /// Class constructor
  const OcptJoinedProjects(this.entries) : isEveryProjectJoined = false;

  /// Create the answer of a list holding [entries] where every project counts as joined.
  const OcptJoinedProjects.everyProject([this.entries = const []]) : isEveryProjectJoined = true;

  /// Tell whether the project whose file is [projectFilePath], whose relay-side id is
  /// [projectId], when it has one, and which holds the screenplays [screenplayIds], was joined:
  /// any one matching is enough.
  bool contains({
    required String projectFilePath,
    required Iterable<String> screenplayIds,
    String? projectId,
  }) =>
      isEveryProjectJoined ||
      entries.any(
        (entry) =>
            entry.isAt(projectFilePath) ||
            entry.projectId == projectId ||
            entry.holdsOneOf(screenplayIds),
      );

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [entries, isEveryProjectJoined];
}

/// The signature reading the projects this device joined, as the services are given it.
typedef OcptJoinedProjectsGetter = Future<OcptJoinedProjects> Function();
