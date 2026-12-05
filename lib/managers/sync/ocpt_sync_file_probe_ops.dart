// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_project_sharing_probe.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_sharing.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Read how a project file is paired with a relay straight out of the file, read-only.
///
/// The file is somebody's project already, so it is never opened through drift: looking at it must
/// not migrate it. `OcptSyncManager` exposes these as `probeProjectSharing`, and
/// `OcptSyncJoinOps` reads the paired id through [readPairing].
abstract final class OcptSyncFileProbeOps {
  /// The extension of the relay store an in-app host keeps beside its project file.
  static const _relayStoreExtension = '.relay.sqlite';

  /// Read the project id and the relay address of the single `sync_pairings` row of the project
  /// file at [path], or null when the file is missing, unreadable, or holds no row or several.
  static ({String projectId, String relayBaseUrl})? readPairing(String path, LogsHelper logger) {
    ({String projectId, String relayBaseUrl})? pairing;
    if (File(path).existsSync()) {
      try {
        final database = sqlite3.open(path, mode: OpenMode.readOnly);
        try {
          final rows = database.select(
            'SELECT project_id, relay_base_url FROM sync_pairings LIMIT 2',
          );
          pairing = rows.length == 1
              ? (
                  projectId: rows.first['project_id'] as String,
                  relayBaseUrl: rows.first['relay_base_url'] as String,
                )
              : null;
        } finally {
          database.dispose();
        }
      } catch (error) {
        logger.w("A project file's pairing can't be read: ${error.runtimeType}");
        pairing = null;
      }
    }

    return pairing;
  }

  /// Tell how the project file at [path] is shared.
  ///
  /// A paired project is **hosted** when both facts below hold, and **synced** otherwise:
  ///
  /// - its relay store, `<project>.relay.sqlite`, sits beside it: the host writes it the first time
  ///   it serves the project and leaves it after hosting stops, so it outlives the session;
  /// - its pairing points at a loopback address: hosting pairs the project with `localhost` and
  ///   keeps that address after it stops, while switching to another relay overwrites it.
  ///
  /// Either fact alone would be wrong: the store stays behind when a project that was hosted here
  /// is switched to a remote relay, and a loopback address with no store is not a relay this app
  /// serves for the project.
  static OcptProjectSharingProbe probe(String path, LogsHelper logger) {
    final pairing = readPairing(path, logger);
    var result = OcptProjectSharingProbe.notShared;
    if (pairing != null) {
      final isHosted =
          File(p.setExtension(path, _relayStoreExtension)).existsSync() &&
          _isLoopback(pairing.relayBaseUrl);
      result = OcptProjectSharingProbe(
        sharing: isHosted ? OcptProjectSharing.hosted : OcptProjectSharing.synced,
        relayProjectId: pairing.projectId,
      );
    }

    return result;
  }

  /// Tell whether [relayBaseUrl] names this machine itself.
  static bool _isLoopback(String relayBaseUrl) {
    final host = Uri.tryParse(relayBaseUrl)?.host ?? '';

    return host == 'localhost' || host == '127.0.0.1' || host == '::1' || host == '[::1]';
  }
}
