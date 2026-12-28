// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_foundation/act_foundation.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_unpacked_project_discard.dart';
import 'package:path/path.dart' as p;

/// What one join has written on this device, which [undo] takes back when the join does not end
/// well: the folder it unpacked into and the marks saying which project it joined (ADR 0046).
class OcptSyncJoinAttempt {
  /// The settings the marks are written in.
  final OcptPropertiesManager propertiesManager;

  /// The logger of the sync manager.
  final MixinActLogger logger;

  /// Every path the unpacking wrote, which it fills and [undo] deletes.
  final writtenPaths = <String>[];

  /// Whether a mark could not be written.
  bool isNotRecorded = false;

  /// The project file being unpacked, null until its place is known.
  String? _projectFilePath;

  /// Whether the folder unpacked into was already there: it is then kept.
  bool _isFolderKept = false;

  /// The ids of the marks this attempt added at [_projectFilePath].
  final _markedIds = <String>{};

  /// Create an attempt that has written nothing.
  OcptSyncJoinAttempt({required this.propertiesManager, required this.logger});

  /// Take note of [path], where the project of id [projectId] is about to be unpacked, and mark it
  /// as joined: false when it could not be, and nothing may then be written there.
  Future<bool> claim({required String path, required String projectId}) {
    _projectFilePath = path;
    _isFolderKept = Directory(p.dirname(path)).existsSync();

    return mark(path: path, projectId: projectId);
  }

  /// Mark the project of id [projectId], whose file is [path] and holds [screenplayIds], as joined,
  /// and tell whether it is.
  Future<bool> mark({
    required String path,
    required String projectId,
    Iterable<String> screenplayIds = const [],
  }) async {
    final wasMarked = (await propertiesManager.loadJoinedProjects()).entries.any(
      (entry) => entry.projectId == projectId && entry.isAt(path),
    );
    final isMarked = await propertiesManager.addJoinedProject(
      path: path,
      projectId: projectId,
      screenplayIds: screenplayIds,
    );
    if (!isMarked) {
      logger.e("A joined project couldn't be remembered as joined: $projectId");
      isNotRecorded = true;
    } else if (!wasMarked) {
      _markedIds.add(projectId);
    }

    return isMarked;
  }

  /// Delete what was unpacked and remove the marks this attempt added. Only the files the
  /// unpacking and the database wrote are deleted, so that what a folder held before, or was given
  /// meanwhile, stays, and a folder the attempt did not make stays too. A mark is kept when the
  /// project file is still there, as when another program holds it: it is still a joined one.
  Future<void> undo() async {
    final path = _projectFilePath;
    if (path == null) {
      return;
    }

    if (writtenPaths.isNotEmpty) {
      OcptUnpackedProjectDiscard.discard(
        logger: logger,
        projectFilePath: path,
        writtenPaths: writtenPaths,
        keepsFolder: _isFolderKept,
      );
    }

    if (File(path).existsSync()) {
      logger.w("A project file of a failed join is still there, it stays marked as joined");
      return;
    }

    for (final projectId in _markedIds) {
      await propertiesManager.removeJoinedProject(path: path, projectId: projectId);
    }
  }
}
