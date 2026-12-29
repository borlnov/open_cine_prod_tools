// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_asset_file_line.dart';
import 'package:path/path.dart' as p;

/// Build the document a row of path [path] and label [label] names, in the project of [project].
OcptAssetRef _document({required String project, required String path, String label = ""}) =>
    OcptAssetRef.fromRow(
      OcptAssetRow(
        id: "asset-1",
        kind: OcptAssetKind.document,
        path: path,
        label: label,
        addedAt: DateTime(2026),
        sortKey: "",
        isDeleted: false,
      ),
      localPath: ocptAssetLocalPathOf(project, path),
    );

/// Run the tests of [OcptAssetFileLine].
void main() {
  late Directory directory;
  late String project;

  setUp(() {
    directory = Directory.systemTemp.createTempSync("ocpt_asset_file_line_");
    project = p.join(directory.path, "movie.ocpt");
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// Pump the line of [asset].
  Future<void> pump(WidgetTester tester, OcptAssetRef asset) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(body: OcptAssetFileLine(asset: asset, onRemoved: null)),
    ),
  );

  test("a file of the project is looked for beside it, a referenced one where it says", () {
    expect(
      _document(project: project, path: "assets/a1/0123456789abcdef.pdf").localPath,
      p.join(directory.path, "assets", "a1", "0123456789abcdef.pdf"),
    );
    expect(_document(project: project, path: "/docs/release.pdf").localPath, "/docs/release.pdf");
    expect(_document(project: project, path: "../x.pdf").localPath, "");
  });

  testWidgets("a document of the project shows its own name, never the file's", (tester) async {
    File(p.join(directory.path, "assets", "a1", "0123456789abcdef.pdf"))
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);

    await pump(
      tester,
      _document(project: project, path: "assets/a1/0123456789abcdef.pdf", label: "Release.pdf"),
    );

    expect(find.text("Release.pdf"), findsOneWidget);
    expect(find.textContaining("0123456789abcdef"), findsNothing);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget);
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, "Release.pdf");
  });

  testWidgets("a document of the project with no name is told as a document", (tester) async {
    await pump(tester, _document(project: project, path: "assets/a1/0123456789abcdef.pdf"));

    expect(find.text("Document"), findsOneWidget);
    expect(find.textContaining("0123456789abcdef"), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
