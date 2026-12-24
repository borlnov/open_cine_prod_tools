// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter/services.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_device_save_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:path/path.dart' as p;

/// Save exports on an Android device, through the system's own file and folder pickers, and put
/// the question of where an export goes.
///
/// The pickers are reached through the platform channel [channelName], which the Android side of
/// the app implements. The files handed over are staged temporary copies: they are removed once the
/// system has answered, whatever it answered.
class OcptDeviceSaveService extends AbsOcptService {
  /// The name of the platform channel.
  static const channelName = "com.borlnov.open_cine_prod_tools/device_save";

  /// The platform channel reaching the Android pickers.
  static const _channel = MethodChannel(channelName);

  /// The platform manager telling Android from the other platforms.
  final PlatformManager platformManager;

  /// Asks the person where an export goes, answering null when they close the question.
  ///
  /// The user interface registers it; while it is null, exports are shared.
  Future<OcptExportDestination?> Function()? destinationAsker;

  /// Class constructor
  OcptDeviceSaveService({required super.logger, required this.platformManager});

  /// Ask where the next export goes: only Android lets the person choose, every other platform
  /// shares. Null means the person closed the question.
  Future<OcptExportDestination?> askDestination() async {
    final asker = destinationAsker;
    if (!platformManager.isAndroid || asker == null) {
      return OcptExportDestination.share;
    }

    return asker();
  }

  /// Save the staged file at [sourcePath] where the person chooses, then remove the staged copy.
  Future<OcptDeviceSaveStatus> saveStagedFile(String sourcePath) async {
    OcptDeviceSaveStatus status;
    try {
      final isSaved = await _channel.invokeMethod<bool>("saveFile", {
        "sourcePath": sourcePath,
        "suggestedName": p.basename(sourcePath),
        "mimeType": _mimeTypeOf(sourcePath),
      });
      status = (isSaved ?? false) ? OcptDeviceSaveStatus.saved : OcptDeviceSaveStatus.cancelled;
    } catch (error, stackTrace) {
      logger.e("A file could not be saved: ${error.runtimeType}", null, stackTrace);
      status = OcptDeviceSaveStatus.failed;
    }

    await _removeStaged([sourcePath]);

    return status;
  }

  /// Save the staged files at [sourcePaths] into the folder the person chooses, then remove the
  /// staged copies.
  ///
  /// `savedNames` holds the names of the files which were written: a file missing from it failed.
  Future<({OcptDeviceSaveStatus status, List<String> savedNames})> saveStagedFiles(
    List<String> sourcePaths,
  ) async {
    OcptDeviceSaveStatus status;
    var savedNames = const <String>[];
    try {
      final names = await _channel.invokeListMethod<String>("saveFiles", {
        "sourcePaths": sourcePaths,
        "mimeTypes": [for (final path in sourcePaths) _mimeTypeOf(path)],
      });
      status = names == null ? OcptDeviceSaveStatus.cancelled : OcptDeviceSaveStatus.saved;
      savedNames = names ?? const [];
    } catch (error, stackTrace) {
      logger.e(
        "${sourcePaths.length} file(s) could not be saved: ${error.runtimeType}",
        null,
        stackTrace,
      );
      status = OcptDeviceSaveStatus.failed;
    }

    await _removeStaged(sourcePaths);

    return (status: status, savedNames: savedNames);
  }

  /// Remove the staged files at [paths]; a file which cannot be removed is left to the system.
  Future<void> _removeStaged(List<String> paths) async {
    for (final path in paths) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          await file.delete();
        }
      } catch (error) {
        logger.w("A staged export could not be removed: ${error.runtimeType}");
      }
    }
  }

  /// Get the MIME type of the file at [path] from its extension. The formats Android does not know
  /// are plain bytes, which keeps their extension as it is.
  static String _mimeTypeOf(String path) => switch (p.extension(path).toLowerCase()) {
    ".pdf" => "application/pdf",
    ".xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".png" => "image/png",
    _ => "application/octet-stream",
  };
}
