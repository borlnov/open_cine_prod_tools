// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';

import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';

/// The part of the properties manager remembering which projects this device joined (ADR 0046).
///
/// The list is kept on this device and never in a project file, which somebody else made. It has no
/// cap, and nothing that only tidies the recent projects touches it. A write answers false, and
/// writes nothing, when the stored list cannot be read.
mixin MixinOcptJoinedProjects {
  /// The logger of the reads and writes of the joined projects.
  static final LogsHelper _joinedLogger = buildOcptLogsHelper("properties");

  /// The key the joined projects are stored under.
  final SharedPrefsItemWithParser<List<OcptJoinedProjectModel>, String> joinedProjects =
      const SharedPrefsItemWithParser<List<OcptJoinedProjectModel>, String>(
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
      return const OcptJoinedProjects.unreadable();
    }

    return OcptJoinedProjects(result.value ?? const []);
  }

  /// Tell whether the project whose file is [path], of relay-side id [projectId], was joined.
  Future<bool> isJoinedProject({required String path, String? projectId}) async =>
      (await loadJoinedProjects()).contains(projectFilePath: path, projectId: projectId);

  /// Remember that the project of id [projectId], whose file is [path], was joined. Another entry
  /// at [path] keeps its id and loses the path.
  Future<bool> addJoinedProject({required String path, required String projectId}) =>
      _rewriteJoinedProjects((current) {
        final added = OcptJoinedProjectModel(path: path, projectId: projectId);

        return [
          for (final entry in _without(current, path))
            if (entry != added) entry,
          added,
        ];
      });

  /// Forget that a joined project sits at [path], since another one is about to: its id stays.
  Future<bool> forgetJoinedProjectPath(String path) =>
      _rewriteJoinedProjects((current) => _without(current, path));

  /// Mark [newPath] as [oldPath] is marked, keeping the latter: what a move asks before anything
  /// opens the copy, so that the mark is there whether the move then succeeds or not. An
  /// unreadable list needs no mark, every project counting as joined already.
  Future<bool> carryJoinedProjectPath({required String oldPath, required String newPath}) async =>
      (await loadJoinedProjects()).isUnreadable ||
      await _rewriteJoinedProjects(
        (current) => [
          ..._without(current, newPath),
          for (final entry in current)
            if (entry.isAt(oldPath))
              OcptJoinedProjectModel(path: newPath, projectId: entry.projectId),
        ],
      );

  /// Move the mark of [oldPath] to [newPath], as a moved project takes it along.
  Future<bool> updateJoinedProjectPath({required String oldPath, required String newPath}) =>
      _rewriteJoinedProjects((current) {
        final moved = [
          for (final entry in current)
            if (entry.isAt(oldPath))
              OcptJoinedProjectModel(path: newPath, projectId: entry.projectId),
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

  /// Store what [rewrite] makes of the joined projects, or nothing when they cannot be read.
  Future<bool> _storeJoinedProjects(
    List<OcptJoinedProjectModel> Function(List<OcptJoinedProjectModel> current) rewrite,
  ) async {
    final current = await loadJoinedProjects();
    if (current.isUnreadable) {
      return false;
    }

    return joinedProjects.store(rewrite(current.entries).toSet().toList());
  }

  /// Get [entries] with those at [path] left with their id only.
  static List<OcptJoinedProjectModel> _without(
    List<OcptJoinedProjectModel> entries,
    String path,
  ) => [
    for (final entry in entries)
      if (entry.isAt(path)) OcptJoinedProjectModel(path: '', projectId: entry.projectId) else entry,
  ];

  /// Parse the stored [value], reading anything that is not an entry as nothing.
  static List<OcptJoinedProjectModel> _parseJoinedProjects(String value) {
    Object? decoded;
    try {
      decoded = jsonDecode(value);
    } on FormatException {
      // The body holds paths, so it is not logged.
      _joinedLogger.w("The joined projects stored in the local storage aren't JSON");
    }

    return [
      if (decoded is List<dynamic>)
        for (final item in decoded)
          if (item is Map<String, dynamic>) ?OcptJoinedProjectModel.fromJson(item),
    ];
  }

  /// Cast the joined projects to the text stored in the local storage.
  static String? _castJoinedProjects(List<OcptJoinedProjectModel> value) =>
      jsonEncode([for (final entry in value) entry.toJson()]);
}
