// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui';

import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hand an export's bytes to the OS share sheet — mobile's only avenue for getting them anywhere,
/// `file_selector`'s `getSaveLocation`/`getDirectoryPath` having no Android or iOS implementation.
///
/// Pure `package:path_provider`/`package:share_plus` wrapper, owned by `OcptExportManager` as a
/// public final field, reached through the manager rather than through `globalGetIt()`, so
/// it can be replaced by a test double — exactly as `OcptSaveLocationService` is for the native
/// save dialog.
class OcptShareService extends AbsOcptService {
  /// The folder of the temporary directory holding every staging folder.
  static const _stagingRootName = "ocpt_exports";

  /// How long a staging folder is left for the application it was shared with.
  static const _stagingLifetime = Duration(days: 1);

  /// The call showing the share sheet, or null for `share_plus`'s own (a test hands another in).
  final Future<ShareResult> Function(ShareParams params)? _share;

  /// Whether the files are shared on Android, or null to ask the platform (a test says).
  final bool? _isAndroid;

  /// Class constructor
  const OcptShareService({required super.logger, this._share, this._isAndroid});

  /// Resolve a writable, per-run temporary directory the share sheet's own files are staged into.
  Future<Directory> temporaryDirectory() => getTemporaryDirectory();

  /// Get the current time, which tells how old a staging folder is.
  DateTime now() => DateTime.now();

  /// Create an empty staging folder of its own for one export, so that two exports of the same
  /// name never write over each other.
  ///
  /// The folders of earlier exports older than a day are removed: a shared file has to outlive the
  /// share sheet, the target application reading it later.
  Future<Directory> stagingDirectory() async {
    final root = Directory(p.join((await temporaryDirectory()).path, _stagingRootName));
    await root.create(recursive: true);
    await _purgeStaging(root);

    return root.createTemp();
  }

  /// Remove the staging folder at [path] and what it holds, once nothing reads it any more.
  Future<void> discardStagingDirectory(String path) async {
    try {
      await Directory(path).delete(recursive: true);
    } catch (error) {
      logger.w("A staging folder could not be removed: ${error.runtimeType}");
    }
  }

  /// Show the OS share sheet for the files at [paths], all in the one gesture.
  ///
  /// [sharePositionOrigin] anchors the popover the share sheet opens as on an iPad or a Mac; the OS
  /// call throws there without one, which is why every `OcptExportManager` export method threads
  /// one down from the tapped `Export` control's own `RenderBox` (a manager sees no
  /// `BuildContext`). It is ignored, and safe to leave null, on every other platform.
  ///
  /// On Android, where `share_plus` copies the files to a cache of its own before it opens the
  /// sheet, the staging folder of each is removed once the call has answered. Elsewhere it is left
  /// for the application reading it later (see [stagingDirectory]).
  ///
  /// Answers [OcptShareStatus.shared] when the platform says the share went through or cannot say
  /// (`unavailable`), [OcptShareStatus.dismissed] when the user closed the sheet, and
  /// [OcptShareStatus.failed] when the call raised — logged, exactly like the manager's own writes.
  Future<OcptShareStatus> shareFiles({
    required List<String> paths,
    Rect? sharePositionOrigin,
  }) async {
    OcptShareStatus status;
    try {
      final result = await (_share ?? SharePlus.instance.share)(
        ShareParams(
          files: [for (final path in paths) XFile(path)],
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
      status = result.status == ShareResultStatus.dismissed
          ? OcptShareStatus.dismissed
          : OcptShareStatus.shared;
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to share ${paths.length} file(s), error: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      status = OcptShareStatus.failed;
    }

    if (_isAndroid ?? Platform.isAndroid) {
      await _discardStagingOf(paths);
    }

    return status;
  }

  /// Remove the staging folders holding the files at [paths], and nothing else.
  Future<void> _discardStagingOf(List<String> paths) async {
    for (final folder in {for (final path in paths) p.dirname(path)}) {
      if (p.basename(p.dirname(folder)) == _stagingRootName) {
        await discardStagingDirectory(folder);
      }
    }
  }

  /// Remove the staging folders under [root] which are older than [_stagingLifetime].
  Future<void> _purgeStaging(Directory root) async {
    try {
      final limit = now().subtract(_stagingLifetime);
      await for (final entry in root.list()) {
        if (entry is Directory && entry.statSync().modified.isBefore(limit)) {
          await discardStagingDirectory(entry.path);
        }
      }
    } catch (error) {
      logger.w("The old staging folders could not be listed: ${error.runtimeType}");
    }
  }
}
