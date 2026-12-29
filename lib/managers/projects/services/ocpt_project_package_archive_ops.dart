// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';

/// Write the zip of a project package.
abstract final class OcptProjectPackageArchiveOps {
  /// Stream [manifest] and the staged database into the zip at [packageFilePath], followed by
  /// every file [OcptProjectPackageManifest.assets] names.
  ///
  /// Each file is added through `ZipFileEncoder.addFile`, which reads it as a stream: the two
  /// hundred scouting photos of an ordinary location scout never sit in memory at once. It runs in
  /// an isolate of its own, since compressing is what a large project spends seconds on.
  static Future<void> write({
    required String packageFilePath,
    required String stagedDatabasePath,
    required OcptProjectPackageManifest manifest,
  }) => _inIsolate(packageFilePath, const JsonEncoder.withIndent("  ").convert(manifest.toJson()), [
    (stagedDatabasePath, ocptPackageDatabaseEntry),
    for (final asset in manifest.assets) (asset.originalPath, asset.entry),
  ]);

  /// Run [_zip] in an isolate. A method of its own, so that the closure sent there holds these
  /// three values and nothing else.
  static Future<void> _inIsolate(
    String packageFilePath,
    String manifestJson,
    List<(String, String)> files,
  ) => Isolate.run(() => _zip(packageFilePath, manifestJson, files));

  /// Write the zip at [packageFilePath]: the manifest, then each of [files] under its entry name.
  static Future<void> _zip(
    String packageFilePath,
    String manifestJson,
    List<(String, String)> files,
  ) async {
    final encoder = ZipFileEncoder();
    encoder.create(packageFilePath);

    try {
      encoder.addArchiveFile(
        ArchiveFile.bytes(ocptPackageManifestEntry, utf8.encode(manifestJson)),
      );
      for (final (path, entry) in files) {
        await encoder.addFile(File(path), entry);
      }
    } finally {
      await encoder.close();
    }
  }
}
