// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_device_copy_ops.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Run the tests of [OcptProjectDeviceCopyOps].
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('deleting a project removes no folder a row names outside the assets one', () async {
    final sandbox = await Directory.systemTemp.createTemp('ocpt_device_copy_');
    addTearDown(() => sandbox.delete(recursive: true));
    final projects = p.join(sandbox.path, 'projects');
    final projectPath = p.join(projects, 'movie.ocpt');
    File write(String path) => File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    final bystanders = [
      write(p.join(projects, 'neighbour.ocpt')),
      write(p.join(projects, 'assets', 'keep.txt')),
      write(p.join(sandbox.path, 'other', 'keep.txt')),
    ];
    final owned = write(p.join(projects, 'assets', 'a1', 'picture.jpg'));
    final database = sqlite3.open(projectPath)..execute('CREATE TABLE assets (id TEXT, path TEXT)');
    for (final path in ['x.jpg', '../other/x.jpg', 'assets/x.jpg', 'assets/a1/picture.jpg']) {
      database.execute('INSERT INTO assets (id, path) VALUES (?, ?)', [path, path]);
    }
    database.execute("INSERT INTO assets (id, path) VALUES ('erased', '')");
    final left = write(p.join(projects, 'assets', 'erased', 'release.pdf'));
    database.dispose();

    await OcptProjectDeviceCopyOps.delete(
      projectPath,
      mobileProjectsPath: projects,
      logger: buildOcptLogsHelper("test"),
    );

    expect(owned.parent.existsSync(), isFalse);
    expect(left.parent.existsSync(), isFalse);
    expect(File(projectPath).existsSync(), isFalse);
    for (final file in bystanders) {
      expect(file.existsSync(), isTrue, reason: file.path);
    }
  });
}
