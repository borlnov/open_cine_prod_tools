// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';

import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:collection/collection.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';

/// The part of the properties manager remembering which projects this device joined (ADR 0046).
///
/// The list is kept on this device and never in a project file, which somebody else made. It has no
/// cap, and nothing that only tidies the recent projects touches it. A list that cannot be read in
/// full counts every project as joined, and the next write stores that fact ([_everyProjectKey])
/// with the entries it could read: what was lost is never read as never joined.
mixin MixinOcptJoinedProjects {
  /// The key of the stored item saying that every project counts as joined.
  static const _everyProjectKey = "everyProject";

  /// The logger of the reads and writes of the joined projects.
  static final LogsHelper _joinedLogger = buildOcptLogsHelper("properties");

  /// The key the joined projects are stored under.
  final SharedPrefsItemWithParser<OcptJoinedProjects, String> joinedProjects =
      const SharedPrefsItemWithParser<OcptJoinedProjects, String>(
        "JOINED_PROJECTS",
        parser: _parseJoinedProjects,
        castTo: _castJoinedProjects,
      );

  /// The write still running, which the next one waits for, null when none is.
  Future<void>? _pendingJoinedWrite;

  /// Get the projects this device joined.
  Future<OcptJoinedProjects> loadJoinedProjects() async {
    final result = await joinedProjects.load();
    if (result.isError) {
      _joinedLogger.w("The joined projects couldn't be read, every project counts as joined");
      return const OcptJoinedProjects.everyProject();
    }

    return result.value ?? const OcptJoinedProjects([]);
  }

  /// Tell whether the project whose file is [path], of relay-side id [projectId], holding the
  /// screenplays [screenplayIds], was joined.
  Future<bool> isJoinedProject({
    required String path,
    String? projectId,
    Iterable<String> screenplayIds = const [],
  }) async => (await loadJoinedProjects()).contains(
    projectFilePath: path,
    projectId: projectId,
    screenplayIds: screenplayIds,
  );

  /// Remember that the project of id [projectId], whose file is [path] and which holds the
  /// screenplays [screenplayIds], was joined. The screenplays already remembered for it at [path]
  /// are kept, and another entry at [path] keeps its id and loses the path.
  Future<bool> addJoinedProject({
    required String path,
    required String projectId,
    Iterable<String> screenplayIds = const [],
  }) => _rewriteJoinedProjects((current) {
    bool isSame(OcptJoinedProjectModel entry) => entry.projectId == projectId && entry.isAt(path);
    final added = OcptJoinedProjectModel(
      path: path,
      projectId: projectId,
      screenplayIds: {
        for (final entry in current.where(isSame)) ...entry.screenplayIds,
        ...screenplayIds,
      }.toList(),
    );

    return [..._without(current.where((entry) => !isSame(entry)), path), added];
  });

  /// Take back the entry of [projectId] at [path], as a join that failed does.
  Future<bool> removeJoinedProject({required String path, required String projectId}) =>
      _rewriteJoinedProjects(
        (current) => [
          for (final entry in current)
            if (entry.projectId != projectId || !entry.isAt(path)) entry,
        ],
      );

  /// Forget that a joined project sits at [path], since another one is about to: its id stays.
  Future<bool> forgetJoinedProjectPath(String path) =>
      _rewriteJoinedProjects((current) => _without(current, path));

  /// Mark [newPath] as [oldPath] is marked, keeping the latter: what a move asks before anything
  /// opens the copy, so that the mark is there whether the move then succeeds or not.
  Future<bool> carryJoinedProjectPath({required String oldPath, required String newPath}) =>
      _rewriteJoinedProjects(
        (current) => [
          ..._without(current, newPath),
          for (final entry in current)
            if (entry.isAt(oldPath)) entry.withPath(newPath),
        ],
      );

  /// Move the mark of [oldPath] to [newPath], as a moved project takes it along.
  Future<bool> updateJoinedProjectPath({required String oldPath, required String newPath}) =>
      _rewriteJoinedProjects((current) {
        final moved = [
          for (final entry in current)
            if (entry.isAt(oldPath)) entry.withPath(newPath),
        ];
        if (moved.isEmpty) {
          return current;
        }

        return [
          for (final entry in _without(current, newPath))
            if (!entry.isAt(oldPath)) entry,
          ...moved,
        ];
      });

  /// Store what [rewrite] makes of the joined projects, one write at a time, and tell whether the
  /// stored list now says it.
  Future<bool> _rewriteJoinedProjects(
    List<OcptJoinedProjectModel> Function(List<OcptJoinedProjectModel> current) rewrite,
  ) {
    final previous = _pendingJoinedWrite;
    final write = previous == null
        ? _storeJoinedProjects(rewrite)
        : previous.then((_) => _storeJoinedProjects(rewrite));
    final settled = write.then<void>((_) {}, onError: (Object _) {});
    _pendingJoinedWrite = settled;
    unawaited(
      settled.whenComplete(() {
        if (identical(_pendingJoinedWrite, settled)) {
          _pendingJoinedWrite = null;
        }
      }),
    );

    return write;
  }

  /// Store what [rewrite] makes of the joined projects, or nothing when it changes none.
  Future<bool> _storeJoinedProjects(
    List<OcptJoinedProjectModel> Function(List<OcptJoinedProjectModel> current) rewrite,
  ) async {
    final current = await loadJoinedProjects();
    final entries = rewrite(current.entries).toSet().toList();
    if (const ListEquality<OcptJoinedProjectModel>().equals(entries, current.entries)) {
      return true;
    }

    return joinedProjects.store(
      current.isEveryProjectJoined
          ? OcptJoinedProjects.everyProject(entries)
          : OcptJoinedProjects(entries),
    );
  }

  /// Get [entries] with those at [path] left with their ids only.
  static List<OcptJoinedProjectModel> _without(
    Iterable<OcptJoinedProjectModel> entries,
    String path,
  ) => [
    for (final entry in entries)
      if (entry.isAt(path)) entry.withPath('') else entry,
  ];

  /// Parse the stored [value]: anything that is not a list of entries counts every project as
  /// joined.
  static OcptJoinedProjects _parseJoinedProjects(String value) {
    Object? decoded;
    try {
      decoded = jsonDecode(value);
    } on FormatException {
      // The body holds paths, so it is not logged.
      _joinedLogger.w("The joined projects stored in the local storage aren't JSON");
    }

    if (decoded is! List<dynamic>) {
      return const OcptJoinedProjects.everyProject();
    }

    final entries = <OcptJoinedProjectModel>[];
    var isEveryProject = false;
    for (final item in decoded) {
      final entry = item is Map<String, dynamic> && item[_everyProjectKey] != true
          ? OcptJoinedProjectModel.fromJson(item)
          : null;
      if (entry == null) {
        isEveryProject = true;
      } else {
        entries.add(entry);
      }
    }

    return isEveryProject ? OcptJoinedProjects.everyProject(entries) : OcptJoinedProjects(entries);
  }

  /// Cast the joined projects to the text stored in the local storage.
  static String? _castJoinedProjects(OcptJoinedProjects value) => jsonEncode([
    if (value.isEveryProjectJoined) const {_everyProjectKey: true},
    for (final entry in value.entries) entry.toJson(),
  ]);
}
