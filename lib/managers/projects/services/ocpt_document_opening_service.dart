// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui';

import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_share_service.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_readable_file_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_open_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hand the file of a document or a receipt to the system: the default application on a desktop,
/// the share sheet on a phone or a tablet.
///
/// Only a file whose path on this device ends with an extension a project file may have
/// (`ocptDocumentFileExtensions`) is handed over, whatever a row says of it.
///
/// A file the project owns is named after its digest, so a copy of it under its original name
/// ([ocptReadableFileName]) is what is handed over. Such a copy holds personal data: it sits in a
/// folder of the app's own inside the temporary directory, created readable by this user alone, and
/// [clear] removes those folders, which the owner does when the project closes and when the app
/// starts. Neither a path nor a name is ever logged.
class OcptDocumentOpeningService extends AbsOcptService {
  /// What the folders holding the copies are named after, a random part following.
  static const folderPrefix = 'ocpt_document_';

  /// What opens a file on a desktop.
  final Future<bool> Function(Uri uri) _launcher;

  /// Where the folders of the copies are made.
  final Future<Directory> Function() _temporaryDirectory;

  /// The share sheet of a phone or a tablet.
  final OcptShareService _share;

  /// Class constructor. The launcher, the temporary directory and the share sheet are what a test
  /// replaces.
  OcptDocumentOpeningService({
    required super.logger,
    this._launcher = launchUrl,
    this._temporaryDirectory = getTemporaryDirectory,
    OcptShareService? share,
  }) : _share = share ?? OcptShareService(logger: logger);

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await clear();
  }

  /// Hand the file at [localPath] to the system, under the name made from [label] when the project
  /// owns it ([isOwned]); [isMobile] shares it instead, the sheet anchored at
  /// [sharePositionOrigin].
  Future<OcptDocumentOpenStatus> open({
    required String localPath,
    required String label,
    required bool isOwned,
    required bool isMobile,
    Rect? sharePositionOrigin,
  }) async {
    var status = OcptDocumentOpenStatus.failed;
    try {
      if (ocptOwnedDocumentExtensionOf(localPath) != null && File(localPath).existsSync()) {
        final handed = isOwned ? await _copyUnderName(localPath, label) : localPath;
        final isTaken = isMobile
            ? await _share.shareFiles(paths: [handed], sharePositionOrigin: sharePositionOrigin) !=
                  OcptShareStatus.failed
            : await _launcher(Uri.file(handed));
        status = isTaken ? OcptDocumentOpenStatus.opened : OcptDocumentOpenStatus.failed;
      }
    } catch (error) {
      // What the platform raises may name the path, so only its type is logged.
      logger.w('A document could not be opened: ${error.runtimeType}');
    }

    return status;
  }

  /// Remove the folders of the copies. One that cannot be removed, a file of it being open in
  /// another program, is left for the next call. It never throws.
  Future<void> clear() async {
    try {
      await for (final entry in (await _temporaryDirectory()).list()) {
        if (entry is Directory && p.basename(entry.path).startsWith(folderPrefix)) {
          await _remove(entry);
        }
      }
    } catch (error) {
      logger.w('The copies of the documents could not be listed: ${error.runtimeType}');
    }
  }

  /// Remove [folder] and what it holds, or log that it cannot be.
  Future<void> _remove(Directory folder) async {
    try {
      await folder.delete(recursive: true);
    } catch (error) {
      logger.w('A copy of a document could not be removed: ${error.runtimeType}');
    }
  }

  /// Copy the file at [localPath] under the name made from [label], and get the copy's path; the
  /// file's own path when no name can be made or the copy fails.
  Future<String> _copyUnderName(String localPath, String label) async {
    final name = ocptReadableFileName(label: label, localPath: localPath);
    if (name == null) {
      return localPath;
    }

    var handed = localPath;
    try {
      // Made by `mkdtemp` where the temporary directory is shared between users.
      final folder = await (await _temporaryDirectory()).createTemp(folderPrefix);
      handed = (await File(localPath).copy(p.join(folder.path, name))).path;
    } catch (error) {
      logger.w('A document could not be copied to be opened: ${error.runtimeType}');
    }

    return handed;
  }
}
