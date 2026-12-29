// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

/// Records the path of every file, directory or link the code asks `dart:io` for.
base class _RecordingIOOverrides extends IOOverrides {
  /// The paths asked, in order.
  final List<String> asked = [];

  /// Remember [path], then answer as usual.
  @override
  File createFile(String path) {
    asked.add(path);

    return super.createFile(path);
  }

  /// Remember [path], then answer as usual.
  @override
  Directory createDirectory(String path) {
    asked.add(path);

    return super.createDirectory(path);
  }

  /// Remember [path], then answer as usual.
  @override
  Link createLink(String path) {
    asked.add(path);

    return super.createLink(path);
  }

  /// Remember [path], then answer as usual.
  @override
  FileSystemEntityType fseGetTypeSync(String path, bool followLinks) {
    asked.add(path);

    return super.fseGetTypeSync(path, followLinks);
  }

  /// Remember [path], then answer as usual.
  @override
  Future<FileStat> stat(String path) {
    asked.add(path);

    return super.stat(path);
  }
}

/// Run [body] and answer the paths it asked `dart:io` for.
Future<List<String>> recordFileAccess(Future<void> Function() body) async {
  final overrides = _RecordingIOOverrides();
  await IOOverrides.runWithIOOverrides(body, overrides);

  return overrides.asked;
}
