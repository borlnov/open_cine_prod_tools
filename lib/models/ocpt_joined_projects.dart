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

  /// The path of the project file, or the empty string once another project took its place.
  final String path;

  /// The relay-side id of the project.
  final String projectId;

  /// Class constructor
  const OcptJoinedProjectModel({required this.path, required this.projectId});

  /// Tell whether [other] names the same place as this entry: an empty [path] names none.
  bool isAt(String other) => path.isNotEmpty && p.canonicalize(path) == p.canonicalize(other);

  /// Transform the element to a JSON object.
  Map<String, dynamic> toJson() => {_pathKey: path, _projectIdKey: projectId};

  /// Get a string representation of the object, which says nothing of where the project is.
  @override
  String toString() => "OcptJoinedProjectModel(projectId: $projectId)";

  /// Parse the given [json], or answer null when it does not hold both keys as text.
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
    if (pathResult.isError || projectIdResult.isError) {
      return null;
    }

    return OcptJoinedProjectModel(path: pathResult.value!, projectId: projectIdResult.value!);
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path, projectId];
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

  /// Tell whether the project whose file is [projectFilePath] and whose relay-side id is
  /// [projectId], when it has one, was joined: either matching is enough.
  bool contains({required String projectFilePath, String? projectId}) =>
      isEveryProjectJoined ||
      entries.any((entry) => entry.isAt(projectFilePath) || entry.projectId == projectId);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [entries, isEveryProjectJoined];
}

/// The signature reading the projects this device joined, as the services are given it.
typedef OcptJoinedProjectsGetter = Future<OcptJoinedProjects> Function();
